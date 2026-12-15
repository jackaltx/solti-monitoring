#!/usr/bin/env bash
#
# run-podman-tests.sh - Run molecule/podman: systemd test containers on this machine
# (testing-containers images), destroyed after the run. One platform per run by default.
#
# Usage:
#   ./run-podman-tests.sh                        # debian12, logs + metrics
#   ./run-podman-tests.sh -p rocky9 -c logs
#   ./run-podman-tests.sh -p all                 # every platform in molecule/podman/molecule.yml

cd "$(dirname "$(readlink -f "$0")")" || exit 1  # paths below are collection-relative

SCENARIO="podman"
PLATFORM="debian12"
PLATFORMS="debian12 rocky9 ubuntu24 debian13"  # uut-<name> in molecule/podman/molecule.yml
CAPABILITIES="logs,metrics"
OUTPUT_DIR="./verify_output"
DATE_STAMP=$(date +%Y%m%d-%H%M%S)

show_help() {
    cat << HELP
Usage: ${0##*/} [OPTIONS]
Run molecule/podman: systemd test containers on this machine, destroyed after the run.

Options:
    -h, --help                 Display this help and exit
    -p, --platform PLATFORM    ${PLATFORMS// /, } or all (default: ${PLATFORM})
    -c, --capabilities CAPS    comma-separated (default: ${CAPABILITIES});
                               valid: see molecule/vars/capabilities.yml
HELP
}

while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help) show_help; exit 0 ;;
        -p|--platform) PLATFORM="$2"; shift 2 ;;
        -c|--capabilities) CAPABILITIES="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; show_help; exit 1 ;;
    esac
done

if [ "$PLATFORM" = all ]; then
    # One molecule run per platform (molecule takes MOLECULE_PLATFORM_NAME as a platform
    # name, so "all" matches nothing), under one run_id; fail if any platform failed.
    RUN_STARTED="${RUN_STARTED:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"
    RUN_ID="${RUN_ID:-solti-monitoring-$(date -u -d "$RUN_STARTED" +%Y%m%dT%H%M%SZ)-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')}"
    export RUN_ID RUN_STARTED
    failed=()
    for p in $PLATFORMS; do
        "$0" -p "$p" -c "$CAPABILITIES" || failed+=("$p")
    done
    echo
    echo "=== All platforms (${RUN_ID}) ==="
    [ ${#failed[@]} -eq 0 ] && { echo "Status: SUCCESS ($PLATFORMS)"; exit 0; }
    echo "Status: FAILED (${failed[*]})"; exit 1
elif [[ " $PLATFORMS " == *" $PLATFORM "* ]]; then
    export MOLECULE_PLATFORM_NAME="uut-${PLATFORM}"
else
    echo "Unknown platform: $PLATFORM ($PLATFORMS all)"; exit 1
fi

valid_caps=($(grep -oE '^  [a-z0-9_]+:' molecule/vars/capabilities.yml | tr -d ' :'))
IFS=',' read -ra CAPS_ARRAY <<< "$CAPABILITIES"
for cap in "${CAPS_ARRAY[@]}"; do
    if [[ " ${valid_caps[*]} " != *" $cap "* ]]; then
        echo "Error: Invalid capability '$cap' (valid: ${valid_caps[*]})"; exit 1
    fi
done
export MOLECULE_CAPABILITIES="$CAPABILITIES"
TEST_NAME="${SCENARIO}-${PLATFORM}"

mkdir -p "$OUTPUT_DIR"
LOG_FILE="${OUTPUT_DIR}/${TEST_NAME}-test-${DATE_STAMP}.out"

# Run record: one run_id for every platform in this run
RUN_STARTED="${RUN_STARTED:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"
RUN_ID="${RUN_ID:-solti-monitoring-$(date -u -d "$RUN_STARTED" +%Y%m%dT%H%M%SZ)-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')}"
export RUN_ID RUN_STARTED RUN_RECORD_TOOL="run-podman-tests.sh"

{
    echo "=== Molecule Podman Test ==="
    echo "Date:         $(date)"
    echo "Capabilities: $CAPABILITIES"
    echo "Platform:     $PLATFORM ($MOLECULE_PLATFORM_NAME)"
    echo "Run:          $RUN_ID"
    echo "Log:          $LOG_FILE"
    echo "============================"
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
source ~/.secrets/LabProvision 2>/dev/null || true  # LAB_TLD: registry host for the images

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
