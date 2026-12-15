# Test Results: run records and Obsidian notes

Every molecule verify writes two things for each platform:

- a **run record** (`run.json`): the standard format every consumer reads
  (`molecule/shared/run-record/SCHEMA.md`);
- **Obsidian notes**: one note per capability, a run summary and hub notes, for browsing.

The code for both is shared with solti-docker and solti-podman. Its source is
`jackaltx/molecule-shared/` and `bin/sync-molecule-shared.sh` copies it into
`molecule/shared/obsidian/` and `molecule/shared/run-record/`, so edit it there, not here.

## Results

Each capability (`logs`, `metrics`) is one result with `kind: capability`. A capability fails
if one of its role verify tasks fails, or if its integration checks (`verify-logs.yml`,
`verify-metrics-v3.yml`) report a failed check. Every capability is verified even after one
fails; the play fails at the end. To test the failure path:

```bash
VERIFY_FAIL_CAPABILITY=logs ./run-podman-tests.sh -p debian12
```

## Where

```text
verify_output/runs/<run_id>/<platform>.json        run record, always local

$OBSIDIAN_VAULT/monitoring/                        when OBSIDIAN_VAULT is a directory
verify_output/obsidian/                            otherwise
├── README.md                    map of content: by platform, by capability
├── index.md                     every run, newest first
├── Debian-12-Index.md           one per distribution
├── Logs-Capability.md           one per capability
├── Metrics-Capability.md
└── runs/<date>-<distro>-<time>/ write once, never changed
    ├── run-summary.md
    ├── logs-capability.md       result, failing task, and the verify output (collapsed)
    ├── metrics-capability.md
    ├── preverify-diagnostics.md
    └── postverify-diagnostics.md
```

`OBSIDIAN_VAULT` is the mount of the vault's root (one per machine), e.g. `/opt/obsidian_vault`;
notes go into its `monitoring/` folder. `OBSIDIAN_ENABLED=false` turns the notes off; the run
record is always written.

## Hub notes

The hub notes are rebuilt after every run from the notes in `runs/` by
`molecule/shared/obsidian/regenerate_indices.py`. To rebuild them by hand:

```bash
python3 molecule/shared/obsidian/regenerate_indices.py "$OBSIDIAN_VAULT/monitoring" \
    --collection solti-monitoring --prefix monitoring/
```

Runs written before the shared code (`run-<timestamp>.md`, `capabilities_tested`) are still
indexed.

## Matrix notification

Verify can post the result to a Matrix room (`molecule/shared/verify/matrix-notify.yml`, module
`jackaltx.solti_matrix_mgr.matrix_event`; event formats in solti-matrix-mgr's
`docs/event-schemas.md`):

```bash
export MATRIX_NOTIFY_ENABLED=true
export MATRIX_HOMESERVER_URL=https://matrix.example.com
export MATRIX_ROOM_ID='#test-results:example.com'
export MATRIX_ACCESS_TOKEN=...
```

**Currently broken:** `matrix-notify.yml` is a whole playbook but verify includes it as a task
file, and it still reads the old `all_verify_*` facts. Leave it off until it is rewired to
read `verify_results`.
