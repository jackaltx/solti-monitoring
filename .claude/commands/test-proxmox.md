# /test-proxmox - Full VM Integration Testing

## Purpose

Run the `proxmox-clone` molecule scenario: a fresh linked clone of the latest template on a
Proxmox node, destroyed after the run. Use it for final validation on real VMs.

## Parameters

1. **Distro** (optional): `debian12` (default), `debian13`, `rocky9`, `rocky10`
   (also accept `debian` → `debian12`, `rocky` → `rocky9`)
2. **Capabilities** (optional): `all` (default) → `logs,metrics`, or `logs`, `metrics`
3. **Slot** (optional): a clone slot name; default is the slots file's
   `clone_default_slot_monitoring`. Two runs at once need two slots.

## Process

1. From the collection root, show what will run, then:

   ```bash
   ./run-proxmox-tests.sh -d <distro> -c <capabilities> [-n <slot>]
   ```

   About 7 minutes per run. Run it in the background and wait for it to finish.

2. Report:
   - the summary at the end of the log
     (`verify_output/proxmox-clone-<slot>-<distro>-test-<date>.out`)
   - each capability's result (the `Capability results` task)
   - where the notes and the run record went
   - on failure: the failing capability, task and message; and whether the clone was destroyed
     (`ssh <node> sudo qm list`; destroy only touches `uut-monitoring-clone` in 9100–9199)

## Usage Examples

```text
/test-proxmox                     # Debian 12
/test-proxmox rocky10 metrics
/test-proxmox debian13 all <slot-b>
```

## Prerequisites

- The workspace venv `../solti-venv` (or a local `solti-venv`); the runner activates it
- A slots file: `CLONE_SLOTS_FILE`, default `../solti-inventory/proxmox-clones.yml`
  (example: `molecule/proxmox-clone/clone-slots.example.yml`)
- SSH to the slot's node with passwordless `sudo qm`; no Proxmox API token is needed
- `jackaltx.solti_platforms` installed (clone_latest_template) and templates on the node
