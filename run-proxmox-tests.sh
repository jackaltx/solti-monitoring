#!/usr/bin/env bash
#
# run-proxmox-tests.sh - Run molecule/proxmox-clone: a fresh linked clone of the latest
# template on a Proxmox node (qm over SSH, no API token), destroyed after the run.
#
# Usage:
#   ./run-proxmox-tests.sh                       # debian12, logs + metrics, default slot
#   ./run-proxmox-tests.sh -d rocky9 -c logs
#   ./run-proxmox-tests.sh -n <slot> -d debian13 # second slot, alongside a default-slot run

cd "$(dirname "$(readlink -f "$0")")" || exit 1  # paths below are collection-relative

SCENARIO="proxmox-clone"
DISTRO="debian12"
SLOT=""  # default: clone_default_slot_monitoring in the slots file
CLONE_SLOTS_FILE="${CLONE_SLOTS_FILE:-../solti-inventory/proxmox-clones.yml}"
[ -f "$CLONE_SLOTS_FILE" ] || CLONE_SLOTS_FILE="molecule/proxmox-clone/clone-slots.example.yml"
CLONE_DISTROS="debian12 debian13 rocky9 rocky10"
CAPABILITIES="logs,metrics"
OUTPUT_DIR="./verify_output"
DATE_STAMP=$(date +%Y%m%d-%H%M%S)

show_help() {
    cat << HELP
Usage: ${0##*/} [OPTIONS]
Run molecule/proxmox-clone: fresh clone of the latest template, destroyed after the run.

Options:
    -h, --help                 Display this help and exit
    -d, --distro DISTRO        ${CLONE_DISTROS// /, } (default: ${DISTRO})
    -n, --slot SLOT            clone slot (node, VMID, IP, memory, cores, disk) from
                               \$CLONE_SLOTS_FILE (now: ${CLONE_SLOTS_FILE});
                               default: clone_default_slot_monitoring. One run per slot
                               at a time; different slots run in parallel
    -c, --capabilities CAPS    comma-separated (default: ${CAPABILITIES});
                               valid: see molecule/vars/capabilities.yml
HELP
}

while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help) show_help; exit 0 ;;
        -d|--distro) DISTRO="$2"; shift 2 ;;
        -n|--slot) SLOT="$2"; shift 2 ;;
        -c|--capabilities) CAPABILITIES="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; show_help; exit 1 ;;
    esac
done

if [[ " $CLONE_DISTROS " != *" $DISTRO "* ]]; then
    echo "Unknown distro: $DISTRO ($CLONE_DISTROS)"; exit 1
fi

valid_caps=($(grep -oE '^  [a-z0-9_]+:' molecule/vars/capabilities.yml | tr -d ' :'))
IFS=',' read -ra CAPS_ARRAY <<< "$CAPABILITIES"
for cap in "${CAPS_ARRAY[@]}"; do
    if [[ " ${valid_caps[*]} " != *" $cap "* ]]; then
        echo "Error: Invalid capability '$cap' (valid: ${valid_caps[*]})"; exit 1
    fi
done

# Resolve the slot from the slots file (molecule reads the same file via CLONE_SLOT)
SLOT_INFO=$(python3 - "$CLONE_SLOTS_FILE" "$SLOT" <<'PY'
import sys, yaml
data = yaml.safe_load(open(sys.argv[1]))
slots = data.get("clone_slots", {})
name = sys.argv[2] or data.get("clone_default_slot_monitoring") or data.get("clone_default_slot", "")
if name not in slots:
    sys.exit(f"Unknown slot '{name}' (have: {' '.join(slots)}) in {sys.argv[1]}")
s = slots[name]
missing = [k for k in ("node", "vmid", "ip", "gateway", "netmask", "memory", "cores", "disk") if k not in s]
if missing:
    sys.exit(f"Slot '{name}' is missing: {', '.join(missing)}")
print(name, s["node"], s["vmid"], s["ip"], s["memory"], s["cores"], s["disk"])
PY
) || exit 1
read -r SLOT SLOT_NODE SLOT_VMID SLOT_IP SLOT_MEM SLOT_CORES SLOT_DISK <<< "$SLOT_INFO"
export CLONE_SLOTS_FILE="$(readlink -f "$CLONE_SLOTS_FILE")" CLONE_SLOT="$SLOT" CLONE_DISTRO="$DISTRO"
# Own molecule state per slot, so parallel runs don't reset each other
export MOLECULE_EPHEMERAL_DIRECTORY="${HOME}/.ansible/tmp/molecule.proxmox-clone-mon-${SLOT}"
export MOLECULE_CAPABILITIES="$CAPABILITIES"
TEST_NAME="${SCENARIO}-${SLOT}-${DISTRO}"

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${OUTPUT_DIR}/${TEST_NAME}-test-${DATE_STAMP}.out"

# Run record: one run_id for every platform in this run
RUN_STARTED="${RUN_STARTED:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"
RUN_ID="${RUN_ID:-solti-monitoring-$(date -u -d "$RUN_STARTED" +%Y%m%dT%H%M%SZ)-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')}"
export RUN_ID RUN_STARTED RUN_RECORD_TOOL="run-proxmox-tests.sh"

{
    echo "=== Molecule Proxmox Clone Test ==="
    echo "Date:         $(date)"
    echo "Capabilities: $CAPABILITIES"
    echo "Clone:        ${DISTRO}, slot ${SLOT}: ${SLOT_NODE} VMID ${SLOT_VMID} ${SLOT_IP}, ${SLOT_MEM} MiB, ${SLOT_CORES} cores, ${SLOT_DISK}"
    echo "Run:          $RUN_ID"
    echo "Log:          $LOG_FILE"
    echo "==================================="
    echo
} | tee "$LOG_FILE"

# venv: the workspace one (../solti-venv, shared by the collections), else a local one
if [ -d "solti-venv" ]; then
    source solti-venv/bin/activate
elif [ -d "../solti-venv" ]; then
    source ../solti-venv/bin/activate
else
    echo "No solti-venv here or in ..; create it with ../bin/solti-venv.sh (workspace root)"; exit 1
fi
source ~/.secrets/LabProvision 2>/dev/null || true

TEMP_OUTPUT=$(mktemp)
{
    # Clear molecule state first, so a leftover prepared=true can't skip prepare
    molecule reset -s "$SCENARIO" 2>&1
    molecule test -s "$SCENARIO" 2>&1
    echo $? > "$TEMP_OUTPUT"
} | tee -a "$LOG_FILE"
TEST_EXIT_CODE=$(cat "$TEMP_OUTPUT")
rm -f "$TEMP_OUTPUT"

{
    echo
    echo "=== Test Summary ==="
    echo "Completed: $(date)"
    if [ "$TEST_EXIT_CODE" -eq 0 ]; then echo "Status: SUCCESS"; else echo "Status: FAILED (exit $TEST_EXIT_CODE)"; fi
} | tee -a "$LOG_FILE"

ln -sf "$(basename "${LOG_FILE}")" "${OUTPUT_DIR}/latest_${TEST_NAME//-/_}_test.out"
[ "$TEST_EXIT_CODE" -eq 0 ] && echo "Tests completed successfully. Log: $LOG_FILE" || { echo "Tests failed. Log: $LOG_FILE"; exit 1; }
