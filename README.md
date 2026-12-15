# Ansible Collection - jackaltx.solti_monitoring

A comprehensive monitoring ecosystem for modern infrastructure, integrating metrics and log collection using Telegraf, InfluxDB3, Alloy, and Loki. This collection is organized to be tested via Molecule using containers and virtual machines.

Roles are tested in three environments on RHEL and Debian distributions: locally with Podman containers for fast iteration, on Proxmox-hosted virtual machines for full-stack validation, and via GitHub Actions CI for automated regression testing.

This project demonstrates how to:

- reuse molecule framework for multiple distribution on containers and VMs
- build a dynamic ansible playbooks using bash scripts
- integrate reusable testing inside of a role  during development
- build and navigate a testing dictionary which can be used inside of a mind-map tool

## What is SOLTI?

**S**ystems **O**riented **L**aboratory **T**esting & **I**ntegration (SOLTI) is a suite of Ansible collections designed for defining and testing networked laboratory environments. The project emphasizes methodical testing, system behavior analysis, and component integration to combat entropy and maintain reliable systems.

```
solti/
├── solti-monitoring/   # System monitoring and metrics collection (this project)
├── solti-conductor/    # Proxmox management and orchestration
├── solti-ensemble/     # Security and service hardening
├── solti-podman/       # Rootless Podman service deployment
├── solti-docker/       # Docker Compose service deployment
├── solti-platforms/    # Proxmox VM and template management
├── solti-matrix-mgr/   # Matrix user/room provisioning
└── solti-matrix-bots/  # Matrix bot deployment
```

## Architecture Overview

The collection is built around parallel monitoring pipelines with comprehensive testing frameworks.

Recently the project started to focus on "active response" technologies.

### Monitoring Pipelines

#### Metrics Pipeline

- **[Telegraf](roles/telegraf/README.md)** (Client): Collects system and application metrics
- **[InfluxDB3](roles/influxdb3/README.md)** (Server): Stores time-series metrics data
- Supports customizable input plugins and multiple output configurations

#### Logging Pipeline

- **[Alloy](roles/alloy/README.md)** (Client): Collects and forwards system and application logs
- **[Loki](roles/loki/README.md)** (Server): Stores and indexes log data
- Flexible configuration for various log sources and filtering

### Testing Framework

- **Molecule Testing**: Multiple test scenarios for different environments
  - GitHub CI integration with Podman containers
  - Proxmox VM testing for full-stack verification
  - Local development testing with quick feedback loops

- **Verification System**: Multi-level verification tasks for deep testing
  - Component-level verification
  - Integration verification across components
  - System-level verification of the entire stack

- **Utility Scripts**: Purpose-built scripts for efficient operations
  - `svc-manage.sh`: Service lifecycle (deploy/remove) and any role task (verify/verify1/...)
  - Integration test runners and reporting tools

## Getting Started

### Prerequisites

- Ansible 2.15 or higher
- Python 3.9 or higher
- For local testing:
  - Podman (primary) or Docker (for container-based testing)
  - Proxmox environment (for VM-based testing)
- Supported platforms:
  - Debian 12/13 (primary support)
  - Rocky Linux 9/10 (supported)
  - Ubuntu 24.04 (supported)

### Installation

```bash
ansible-galaxy collection install jackaltx.solti_monitoring
```

## Core Roles

### Server Components

#### [InfluxDB3](roles/influxdb3/README.md)

**Time Series Database for Metrics Storage** - Automated InfluxDB v3.x installation with bucket management, token-based authentication, and S3-compatible object storage backend. The active metrics server role; supersedes the v2.x `influxdb` role.

#### [InfluxDB](roles/influxdb/README.md)

**Time Series Database (v2.x, legacy)** - InfluxDB v2.x installation with local disk and NFS storage options. Not actively maintained; new installations should use `influxdb3`.

#### [Loki](roles/loki/README.md)

**Log Aggregation System** - Horizontally-scalable log storage with label-based indexing. Supports local filesystem, NFS mounts, and S3-compatible object storage. Designed for cost-effective operation without full-text indexing, focusing on efficient label-based queries.

### Client Components

#### [Telegraf](roles/telegraf/README.md)

**Metrics Collection Agent** - Collects system and application metrics with support for multiple input plugins (CPU, memory, disk, network, Apache, MySQL, Redis, Memcached). Configurable outputs to multiple InfluxDB instances with automatic token discovery for local installations.

#### [Alloy](roles/alloy/README.md)

**Log Collection Agent** - Modern log collector based on Grafana Alloy. Supports systemd journal, file sources, and application-specific log parsing for Apache, Bind9, Fail2ban, mail services, WireGuard, and Gitea. Includes multi-line log support and label enrichment.

### Support Components

#### [NFS Client](roles/nfs-client/README.md)

**NFS Storage Support** - Manages NFS client installation and mount configuration with optimized mount options for monitoring components. Supports multiple shares and cross-platform compatibility.

### Testing & Verification

#### [Log Tests](roles/log_tests/README.md)

**Log Pipeline Verification** - Comprehensive testing for the Loki-Alloy log collection stack. Validates service connectivity, data flow, query capabilities, and generates detailed integration reports.

#### [Metrics Tests](roles/metrics_tests/README.md)

**Metrics Pipeline Verification** - Integration testing for the InfluxDB-Telegraf metrics collection stack. Verifies data ingestion, query functionality, bucket configuration, and health status.

## Deployment Patterns

### Quick Deploy with Utility Scripts

This builds a dynamic playbook to manage a service.

```bash
$ ./svc-manage.sh
Usage: svc-manage.sh [-i INVENTORY] [-h HOST] [-y] [-K] <service> <command> [ansible-playbook args]

Services: alloy, influxdb, influxdb3, loki, telegraf
State commands: deploy, remove
Task commands: any file in roles/<service>/tasks/ (verify, verify1, ...)
```

The inventory comes from `-i` or `$SOLTI_INVENTORY`.

Deploy using inventory default groups:

```bash
# Deploy a metrics server
./svc-manage.sh influxdb deploy

# Deploy a log server
./svc-manage.sh loki deploy
```

Or target specific hosts:

```bash
# Deploy clients to specific hosts
./svc-manage.sh -h client01 telegraf deploy
./svc-manage.sh -h client01 alloy deploy
```

### Complete Stack Deployment

```yaml
- name: Deploy Monitoring Server
  hosts: monitoring_servers
  roles:
    - role: influxdb
      vars:
        influxdb_org: "myorg"
        influxdb_bucket: "metrics"
        
    - role: loki
      vars:
        loki_local_storage: true

- name: Deploy Monitoring Agents
  hosts: all_servers
  roles:
    - role: telegraf
      vars:
        telegraf_outputs: ['central']
        telgraf2influxdb_configs:
          central:
            url: "http://monitoring.example.com:8086"
            token: "{{ influxdb_token }}"
            bucket: "telegraf"
            org: "myorg"
            
    - role: alloy
      vars:
        alloy_loki_endpoints:
          - label: main
            endpoint: "monitoring.example.com"
        alloy_monitor_apache: true
```

## Advanced Configuration

### Storage Configuration

#### InfluxDB Storage Options

```yaml
# Local storage (default)
influxdb_data_path: /var/lib/influxdb

# NFS storage
influxdb_data_path: /mnt/nfs/influxdb
mount_nfs_share: true
cluster_nfs_mounts:
  influxdb:
    src: "nfs.example.com:/storage/influxdb"
    path: "/mnt/nfs/influxdb"
    opts: "rw,noatime,bg"
    state: "mounted"
    fstype: "nfs4"
```

#### Loki Storage Options

```yaml
# Local storage
loki_local_storage: true

# S3 storage
loki_local_storage: false
loki_endpoint: "s3.example.com"
loki_s3_bucket: "loki-logs"
loki_key_id: "ACCESS_KEY_ID"
loki_access_key: "SECRET_ACCESS_KEY"
```

### Client Configuration Examples

#### Telegraf with Multiple Outputs

```yaml
telegraf_outputs: ['central', 'local']
telgraf2influxdb_configs:
  central:
    url: "https://central-monitoring.example.com"
    token: "{{ central_token }}"
    bucket: "telegraf"
    org: "central"
  local:
    url: "http://localhost"
    token: "{{ local_token }}"
    bucket: "local_metrics"
    org: "local"
```

#### Alloy with Advanced Log Collection

```yaml
alloy_loki_endpoints:
  - label: main
    endpoint: "loki.example.com"
alloy_monitor_apache: true
alloy_monitor_fail2ban: true
alloy_monitor_mail: true
alloy_monitor_bind9: true
```

## Testing Infrastructure

### Molecule Framework

Three scenarios share the same converge roles and verify:

- **podman**: local systemd containers (Debian 12/13, Rocky 9, Ubuntu 24)
- **proxmox-clone**: a fresh Proxmox VM per run (Debian 12/13, Rocky 9/10), destroyed afterwards
- **github**: CI containers on the GitHub runner (main and PRs to main)

Container images are factory-default SSH containers sourced from the
[`testing-containers`](https://github.com/jackaltx/testing-containers) repo
(Debian 12/13, Rocky 9/10, Ubuntu 24). They are minimal by design — just enough
for Ansible to connect and test against. See
[docs/MOLECULE_TESTING_ARCHITECTURE.md](docs/MOLECULE_TESTING_ARCHITECTURE.md).

### CI Notifications

Lint and syntax check results post to the `#solti-ci` Matrix room via the shared
`notify-matrix` workflow from `solti-matrix-mgr`. When a workflow fails on `main`,
`analyze-failure` sends the failed log to Claude for a root-cause analysis and posts it as a
comment on the pull request (or on the commit).

### Test Results

Every verify writes a run record (`verify_output/runs/<run_id>/<platform>.json`) and
Obsidian notes: one per capability, a run summary, and hub pages by platform and capability.
See [docs/OBSIDIAN_OUTPUT.md](docs/OBSIDIAN_OUTPUT.md).

### Running Tests

#### Podman Tests (Fast, Local)

```bash
./run-podman-tests.sh                      # Debian 12, logs + metrics
./run-podman-tests.sh -p rocky9 -c logs    # one platform, one capability
./run-podman-tests.sh -p all               # every platform
```

#### Proxmox Tests (Full VMs)

```bash
./run-proxmox-tests.sh                          # Debian 12
./run-proxmox-tests.sh -d rocky10               # debian12, debian13, rocky9, rocky10
./run-proxmox-tests.sh -n <slot> -d debian13    # a second slot runs in parallel
```

A slot (node, VMID, IP, size) comes from a private file named by `CLONE_SLOTS_FILE`; see
`molecule/proxmox-clone/clone-slots.example.yml`.

### Verification System

The multi-layered verification system provides confidence in deployment:

1. **Level 0**: Core service functionality
2. **Level 1**: Component interaction  
3. **Level 2**: Advanced functionality

```bash
# Run verification for Loki
./svc-manage.sh loki verify

# Run extended verification
./svc-manage.sh loki verify1

# Run specific tasks
./svc-manage.sh influxdb backup
```

## Utility Scripts

### svc-manage.sh

One generator for both state commands (`deploy`/`remove`, run `main.yml` with become) and task
commands (any `tasks/<file>.yml` via `tasks_from`, no become unless `-K`). Add a capability by
dropping a task file into the role; the script needs no change.

## License

MIT License - see the [LICENSE](LICENSE) file for details

## Authors

- **Jack Lavender** - Infrastructure automation and testing specialist
- **Claude AI** - AI-powered development assistant

This project represents a collaborative effort combining practical infrastructure expertise with systematic documentation and architectural design.
