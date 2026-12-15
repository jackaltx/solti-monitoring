# Molecule Testing Architecture

solti-monitoring is tested with Molecule on containers and on throwaway VMs. Tests are
organized by **capability** (a working stack made of several roles), not by role.

## Capabilities

Defined in `molecule/vars/capabilities.yml`:

| Capability | Roles | Integration check |
| --- | --- | --- |
| `logs` | loki, alloy | `verify-logs.yml`: Alloy ships to Loki, Loki answers queries |
| `metrics` | influxdb3, telegraf | `verify-metrics-v3.yml`: Telegraf writes to InfluxDB 3, write/query round trip |

InfluxDB v2 (`influxdb` role) is no longer tested; v3 is the metrics path.

Each capability entry lists:

- `roles`: what converge installs
- `required_packages`: per distribution, installed by prepare
- `verify_role_tasks`: each role's own `tasks/verify*.yml` (runs in the role's context, with
  its variables)
- `verify_tasks`: integration checks in `molecule/shared/verify/`
- `service_names`, `service_ports`: for the diagnostics

Choose with `MOLECULE_CAPABILITIES` or the runners' `-c` (default `logs,metrics`).

## Verification

`molecule/shared/verify/main.yml` runs for every scenario:

1. pre-verify diagnostics (containers, network, services)
2. per capability (`verify-capability.yml`): the roles' verify tasks, then the integration
   checks. Each capability has its own rescue: a failure marks that capability FAILED and the
   next one still runs.
3. post-verify diagnostics
4. results as `verify_results` (`kind: capability`), written as a run record
   (`run.json`) and as Obsidian notes; see [OBSIDIAN_OUTPUT.md](OBSIDIAN_OUTPUT.md)
5. the play fails if any capability failed

Test the failure path with `VERIFY_FAIL_CAPABILITY=<capability>`.

The roles' `tasks/verify.yml` files are also operational checks: include them from a site
playbook after a deploy (`include_role: … tasks_from: verify.yml`).

The 2-minute pause at the end of converge (metrics capability) is deliberate: Telegraf needs
time to deliver its first metrics before verify queries them.

## Scenarios

| Scenario | Where | Runner | Used for |
| --- | --- | --- | --- |
| `podman` | systemd test containers on this machine | `run-podman-tests.sh` | fast local runs |
| `proxmox-clone` | fresh linked clone of the latest template, destroyed after the run | `run-proxmox-tests.sh` | full VMs |
| `github` | containers on the GitHub runner | `.github/workflows/ci.yml` | CI (main and PRs to main) |

All three use the same converge roles and the shared verify. `molecule/proxmox/` (a fixed VM
started through the Proxmox API) is the old VM scenario; its `converge.yml` is still used by
`proxmox-clone`.

### Containers: `run-podman-tests.sh`

```bash
./run-podman-tests.sh                      # Debian 12, logs + metrics
./run-podman-tests.sh -p rocky9 -c logs    # one platform, one capability
./run-podman-tests.sh -p all               # debian12, rocky9, ubuntu24, debian13
```

Images come from the `testing-containers` repo: factory-default systemd + SSH images,
pulled from the registry named by `LAB_TLD`. The scenario uses Molecule's `default` driver;
create and destroy are `molecule/shared/podman/create.yml` and `destroy.yml`.

### VMs: `run-proxmox-tests.sh`

```bash
./run-proxmox-tests.sh                          # Debian 12, logs + metrics, default slot
./run-proxmox-tests.sh -d rocky9                # debian12, debian13, rocky9, rocky10
./run-proxmox-tests.sh -n <slot> -d debian13    # a second slot runs in parallel
```

- create: `jackaltx.solti_platforms.proxmox_template` `clone_latest_template` on the
  slot's node, run with `qm` over SSH (no API token), memory ballooning off
- prepare: wait for cloud-init, install the capabilities' `required_packages`
- destroy: only a VM named `uut-monitoring-clone` in VMIDs 9100–9199

A **slot** says where a clone runs and how big it is (node, VMID, IP, memory, cores, disk). Slots
live in a private file named by `CLONE_SLOTS_FILE` (your inventory repo); the example is
`molecule/proxmox-clone/clone-slots.example.yml`. One run per slot at a time.

## Credentials in tests

`telegraf_testing: true` makes Telegraf read the InfluxDB 3 token from
`/root/.influxdb3-credentials` on the test host, so tests need no pre-configured tokens. In
production, tokens come from the inventory (`telgraf2influxdb_configs`).

Token handling uses `no_log: "{{ secure_logging }}"`. To see the values while debugging:

```bash
MOLECULE_SECURE_LOGGING=false ./run-podman-tests.sh
```

## Debugging

```bash
source ../solti-venv/bin/activate     # workspace venv (bin/solti-venv.sh at the workspace root)
export MOLECULE_PLATFORM_NAME=uut-debian12
molecule create -s podman && molecule prepare -s podman && molecule converge -s podman
molecule verify -s podman          # repeat as needed
podman exec -it uut-debian12 bash
molecule destroy -s podman
```

Containers fail to boot systemd → check cgroup v2 (`ls /sys/fs/cgroup/cgroup.controllers`);
the platforms run privileged with `cgroupns_mode: host`.

## Writing verify tasks

- Read-only checks: `changed_when: false`; test data written by a check is fine, the platform
  is destroyed afterwards.
- Assertions with a `fail_msg` that says what is wrong.
- An integration check records its capability's result: `capability_failed[capability]` and
  `capability_details[capability]` (a text summary; it lands in the notes and `run.json`, so
  never put secrets in it).
