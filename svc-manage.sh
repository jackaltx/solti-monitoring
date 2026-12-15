#!/usr/bin/env bash
#
# svc-manage - Unified service management for solti-monitoring
#
# Replaces manage-svc.sh (state management) and svc-exec.sh (task execution).
# Same interface as solti-podman/svc-manage.sh.
#
# Usage: svc-manage [-i INVENTORY] [-h HOST] [-y] [-K] <service> <command> [ansible-playbook args]
#
# State commands (deploy/remove) run the full role via main.yml and always
# use --become (password probed automatically).
#
# Task commands (verify/verify1/<any tasks/*.yml>) run tasks_from inside the
# role, with facts and the verify harness vars, and no sudo unless -K is given.
#
# Target: -h HOST, else the <service>_svc group if the inventory has one,
# else the only host of a single-host inventory. Otherwise -h is required.
#
# Examples:
#   ./svc-manage.sh -i inventory/hosts/monitor11.yml loki verify
#   ./svc-manage.sh -i inventory/hosts/monitor11.yml -K loki verify1
#   ./svc-manage.sh -i inventory/hosts/fleur.yml alloy deploy
#   DELETE_DATA=true ./svc-manage.sh -i inventory/hosts/fleur.yml alloy remove

set -e

ANSIBLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SOLTI_INVENTORY:-}"
TEMP_DIR="${ANSIBLE_DIR}/tmp"
HOST=""
YES_FLAG=false
EXPLICIT_INVENTORY=false
USE_SUDO=false

# Internal state mapping: roles use <service>_state: present|absent
declare -A STATE_MAP
STATE_MAP["deploy"]="present"
STATE_MAP["remove"]="absent"

SUPPORTED_STATES=("deploy" "remove")

SUPPORTED_SERVICES=(
    "alloy"
    "influxdb"
    "influxdb3"
    "loki"
    "telegraf"
)

mkdir -p "${TEMP_DIR}"
chmod 700 "${TEMP_DIR}"

TEMP_PLAYBOOK=""
cleanup() {
    if [[ $? -eq 0 && -n "${TEMP_PLAYBOOK}" && -f "${TEMP_PLAYBOOK}" ]]; then
        rm -f "${TEMP_PLAYBOOK}"
    fi
}
trap cleanup EXIT INT TERM

usage() {
    cat << EOF
Usage: $(basename "$0") [-i INVENTORY] [-h HOST] [-y] [-K] <service> <command> [ansible-playbook args]

Options:
  -i INVENTORY   Inventory file or directory (default: \$SOLTI_INVENTORY)
  -h HOST        Target host or group (default: <service>_svc group, or the
                 only host of a single-host inventory)
  -y             Skip safety prompts
  -K             Use sudo for task commands (state commands always do)

State commands (run role main.yml, always become):
  deploy         Install, configure and start the service
  remove         Stop and remove (DELETE_DATA=true also removes data)

Task commands (run tasks_from inside the role, no become unless -K):
  verify         Health checks; no safety prompt
  <task>         Any file in roles/<service>/tasks/ (verify1, initialize, ...)

Services:
$(printf '  %s\n' "${SUPPORTED_SERVICES[@]}")

Examples:
  $(basename "$0") -i inventory/hosts/monitor11.yml loki verify
  $(basename "$0") -i inventory/hosts/fleur.yml alloy deploy
  $(basename "$0") -i inventory/hosts/fleur.yml alloy deploy -e alloy_test_mode=true
EOF
    exit 1
}

is_state() {
    local cmd="$1"
    for s in "${SUPPORTED_STATES[@]}"; do
        [[ "$s" == "$cmd" ]] && return 0
    done
    return 1
}

is_service_valid() {
    local svc="$1"
    for s in "${SUPPORTED_SERVICES[@]}"; do
        [[ "$s" == "$svc" ]] && return 0
    done
    return 1
}

# Hosts matched by a pattern in the inventory (one per line, header dropped)
inventory_hosts() {
    ansible -i "${INVENTORY}" "$1" --list-hosts 2>/dev/null | tail -n +2 | sed 's/^ *//'
}

resolve_target() {
    if [[ -n "$HOST" ]]; then
        echo "$HOST"
        return
    fi
    if [[ -n "$(inventory_hosts "${SERVICE}_svc")" ]]; then
        echo "${SERVICE}_svc"
        return
    fi
    local all; all=$(inventory_hosts all)
    if [[ -n "$all" && $(wc -l <<< "$all") -eq 1 ]]; then
        echo "$all"
        return
    fi
    echo "Error: no ${SERVICE}_svc group and ${INVENTORY} is not a single-host inventory; use -h HOST" >&2
    exit 1
}

is_local_target() {
    local h="$1"
    [[ "$h" == "localhost" || "$h" == "$(hostname -s)" ]]
}

prompt_user() {
    local command="$1"

    [[ "$YES_FLAG" == "true" ]] && return 0
    # verify is read-only: never prompt
    [[ "$command" == verify* ]] && return 0
    # explicit inventory + explicit host = user knows what they're doing
    [[ "$EXPLICIT_INVENTORY" == "true" && -n "$HOST" ]] && return 0

    if is_local_target "$TARGET"; then
        read -rp "Run '${command}' for ${SERVICE} on ${TARGET}. Continue? [Y/n] " r
        [[ "$r" =~ ^[Nn] ]] && echo "Cancelled" && return 1
    else
        echo ""
        echo "WARNING: Remote target"
        echo "  Target:  ${TARGET}"
        echo "  Service: ${SERVICE}"
        echo "  Command: ${command}"
        read -rp "Proceed? [y/N] " r
        [[ ! "$r" =~ ^[Yy] ]] && echo "Cancelled" && return 1
    fi
    return 0
}

# Probe sudo capability. Diagnostics to stderr, flags to stdout.
# A --become-password-file in the extra args wins: adding --ask-become-pass
# as well makes ansible-playbook refuse to run (docs/Fix-manage-svc.md).
probe_sudo() {
    local a
    for a in "${EXTRA_ARGS[@]}"; do
        if [[ "$a" == --become-password-file* || "$a" == --become-pass-file* ]]; then
            echo "--become"
            return
        fi
    done
    echo "Probing sudo on ${TARGET}..." >&2
    if ansible -i "${INVENTORY}" "${TARGET}" -m shell -a "sudo -n true" &>/dev/null; then
        echo "NOPASSWD: no password needed" >&2
        echo "--become"
    else
        echo "Password required" >&2
        echo "--become --ask-become-pass"
    fi
}

generate_state_playbook() {
    local state="${STATE_MAP[$COMMAND]}"
    local delete_data_line=""
    if [[ "$COMMAND" == "remove" && "${DELETE_DATA:-false}" == "true" ]]; then
        delete_data_line="    ${SERVICE}_delete_data: true"
    fi
    cat > "$TEMP_PLAYBOOK" << EOF
---
# Generated by svc-manage: ${SERVICE} ${COMMAND}
- name: ${COMMAND} ${SERVICE}
  hosts: ${TARGET}
  vars:
    ${SERVICE}_state: ${state}
${delete_data_line}
  roles:
    - role: ${SERVICE}
EOF
}

# Task files here need facts and the verify harness vars (the same ones
# molecule's shared verify sets), so this playbook keeps them.
generate_task_playbook() {
    cat > "$TEMP_PLAYBOOK" << EOF
---
# Generated by svc-manage: ${SERVICE}/${COMMAND}
- name: Execute ${COMMAND} for ${SERVICE}
  hosts: ${TARGET}
  vars:
    verify_timestamp: "{{ ansible_facts.date_time.iso8601 }}"
    report_root: "${ANSIBLE_DIR}/verify_output"
    project_root: "${ANSIBLE_DIR}"
    all_verify_results: {}
    all_verify_failed: {}
  tasks:
    - name: "${SERVICE}/${COMMAND}"
      ansible.builtin.include_role:
        name: "${SERVICE}"
        tasks_from: "${COMMAND}"
    # Role verify files record failures in all_verify_failed instead of failing
    # the play (molecule asserts on it later); do the same here.
    - name: "Fail if ${COMMAND} recorded a failure"
      ansible.builtin.assert:
        that: all_verify_failed.values() | select | list | length == 0
        fail_msg: "${SERVICE}/${COMMAND} recorded a failure: {{ all_verify_failed }}"
        quiet: true
EOF
}

# --- Parse options ---
while getopts "i:h:yK" opt; do
    case $opt in
        i) INVENTORY=$OPTARG; EXPLICIT_INVENTORY=true ;;
        h) HOST=$OPTARG ;;
        y) YES_FLAG=true ;;
        K) USE_SUDO=true ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))

[[ $# -lt 2 ]] && { echo "Error: service and command required"; usage; }

SERVICE="$1"
COMMAND="$2"
shift 2
EXTRA_ARGS=("$@")

is_service_valid "$SERVICE" || { echo "Error: unknown service '${SERVICE}'"; usage; }
[[ -n "$INVENTORY" ]] || { echo "Error: inventory required: use -i INVENTORY or set SOLTI_INVENTORY"; exit 1; }
[[ -e "$INVENTORY" ]] || { echo "Error: inventory not found: ${INVENTORY}"; exit 1; }

if ! is_state "$COMMAND" && [[ ! -f "${ANSIBLE_DIR}/roles/${SERVICE}/tasks/${COMMAND}.yml" ]]; then
    echo "Error: '${COMMAND}' is not a state (${SUPPORTED_STATES[*]}) or a task in roles/${SERVICE}/tasks/"
    exit 1
fi

TARGET=$(resolve_target)

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
TEMP_PLAYBOOK="${TEMP_DIR}/${SERVICE}-${COMMAND}-${TIMESTAMP}.yml"

if is_state "$COMMAND"; then
    MODE="state"
    (umask 077 && generate_state_playbook)
else
    MODE="task"
    (umask 077 && generate_task_playbook)
fi

echo "Service:   ${SERVICE}"
echo "Command:   ${COMMAND}  (${MODE} mode)"
echo "Inventory: ${INVENTORY}"
echo "Target:    ${TARGET}"
echo ""
echo "--- playbook ---"
cat "$TEMP_PLAYBOOK"
echo "--- end ---"
echo ""

prompt_user "$COMMAND" || exit 0

SUDO_FLAGS=""
if [[ "$MODE" == "state" || "$USE_SUDO" == "true" ]]; then
    SUDO_FLAGS=$(probe_sudo)
fi

START=$(date +%s)

# Optional Matrix notification — opt-in, silent on failure.
# Sends only when SOLTI_MATRIX_LOG points at an executable matrix-log.py
# (kept outside the collection; config in ~/.secrets/matrix-logger.conf).
# Unset SOLTI_MATRIX_LOG to silence notifications while testing.
matrix_log() {
    [[ -n "${SOLTI_MATRIX_LOG:-}" && -x "${SOLTI_MATRIX_LOG}" ]] || return 0
    "${SOLTI_MATRIX_LOG}" "$@" 2>/dev/null || true
}

matrix_log message "Starting ${COMMAND}: ${SERVICE} on ${TARGET}" --level info

echo "Running: ansible-playbook ${SUDO_FLAGS} -i ${INVENTORY} ${TEMP_PLAYBOOK} ${EXTRA_ARGS[*]}"
set +e
# shellcheck disable=SC2086
ansible-playbook ${SUDO_FLAGS} -i "${INVENTORY}" "${TEMP_PLAYBOOK}" "${EXTRA_ARGS[@]}"
EXIT_CODE=$?
set -e

DURATION=$(( $(date +%s) - START ))

STATUS=$([[ $EXIT_CODE -eq 0 ]] && echo "success" || echo "failure")
matrix_log deployment "${SERVICE}" "${TARGET}" "${STATUS}" \
    --duration "${DURATION}" --details "command=${COMMAND}"

if [[ $EXIT_CODE -eq 0 ]]; then
    echo ""
    echo "Success: ${SERVICE} ${COMMAND} completed (${DURATION}s)"
    rm -f "${TEMP_PLAYBOOK}"
    exit 0
else
    echo ""
    echo "Failed: ${SERVICE} ${COMMAND} (exit ${EXIT_CODE})"
    echo "Playbook preserved for debugging: ${TEMP_PLAYBOOK}"
    exit $EXIT_CODE
fi
