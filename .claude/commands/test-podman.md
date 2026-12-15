# /test-podman - Fast Container Integration Testing

## Purpose

Run the `podman` molecule scenario: systemd test containers on this machine, destroyed after
the run. Fastest way to test the logs and metrics capabilities.

## Parameters

1. **Platform** (optional): `debian12` (default), `rocky9`, `ubuntu24`, `debian13`, `all`
   (also accept `debian` → `debian12`, `rocky` → `rocky9`, `ubuntu` → `ubuntu24`)
2. **Capabilities** (optional): `all` (default) → `logs,metrics`, or `logs`, `metrics`

## Process

1. From the collection root, show what will run, then:

   ```bash
   ./run-podman-tests.sh -p <platform> -c <capabilities>
   ```

   One platform takes about 4 minutes; `all` runs four in turn. Run it in the background
   and wait for it to finish.

2. Report:
   - the summary at the end of the log (`verify_output/podman-<platform>-test-<date>.out`)
   - each capability's result (the `Capability results` task in the log)
   - where the notes went (`$OBSIDIAN_VAULT/monitoring/runs/...`) and the run record
     (`verify_output/runs/<run_id>/<platform>.json`)
   - on failure: the failing capability, task and message

## Usage Examples

```text
/test-podman                  # Debian 12, logs + metrics
/test-podman rocky9 metrics
/test-podman all logs
```

## Prerequisites

- The workspace venv `../solti-venv` (or a local `solti-venv`); `../bin/solti-venv.sh` (workspace root)
  creates or updates it. The runner activates it.
- `LAB_TLD` in `~/.secrets/LabProvision` (registry for the test images)
- Podman with cgroup v2

## Notes

- To keep a container for debugging, use `/test-quick` instead.
- `VERIFY_FAIL_CAPABILITY=<capability>` before the runner tests the failure path.
