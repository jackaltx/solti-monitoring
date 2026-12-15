# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-15

### Added

- telegraf: MariaDB input (`telegraf_client` user on 127.0.0.1, restart on change, `wsrep_*` fields dropped)
- telegraf: `inputs.internal`, conntrack input when the kernel has it, nstat with `dump_zeros`
- telegraf: downsampled long-retention copy of metrics, on by default
- telegraf, influxdb3: `<role>_package_state` for in-place upgrades
- influxdb3: retention per database; `no_log` on token handling
- alloy: `ispconfig_auth` source for ISPConfig panel logins (`alloy_monitor_ispconfig_auth`)
- alloy: `alloy_log_acls`, recursive read plus default ACLs for log trees its groups can't reach
- Molecule `proxmox-clone` scenario: a fresh linked clone per run, destroyed afterwards
  (`run-proxmox-tests.sh`)
- Each test run writes a run record (`run.json`) and Obsidian notes, one result per capability

### Changed

- Molecule `podman` scenario works under Molecule 26 (`driver: default`); platforms Debian 12/13,
  Rocky 9, Ubuntu 24 (`run-podman-tests.sh -p`)
- Verify runs each capability (logs, metrics) on its own: one failure no longer stops the other
- InfluxDB v2 is no longer tested; the metrics path is InfluxDB 3 (`influxdb` role kept, unmaintained)
- CI `github` scenario verifies against InfluxDB 3
- `svc-manage.sh` replaces `manage-svc.sh` and `svc-exec.sh`; Matrix notifications are opt-in
  (`SOLTI_MATRIX_LOG`)
- Facts read through `ansible_facts`; alloy and telegraf verify check the client side only

### Fixed

- The 1.0.1 package left out `roles/shared`, which alloy, loki, telegraf, influxdb and
  influxdb3 include: those roles failed when installed from Galaxy
  (`roles/shared` now has a README and `meta/main.yml`, which Galaxy's import requires)
- telegraf: service enabled and started (Fedora/RHEL packages don't enable it)
- telegraf: inputs collected twice; stale `output-*.conf` files not in `telegraf_outputs` removed
- influxdb3: token could leak in verify output on failure
- influxdb3: force flags cast to bool (strict conditionals in ansible-core 2.22)
- alloy: `ispconfig_auth` never set `auth_result`/`is_alert`; matches ISPConfig's "Failed login for user"
- shared/influxdb: no extra apt repo when `influxdata-archive-keyring` manages it
- `ansible.cfg`: `remote_tmp` per user

### Removed

- Verify Matrix notifier (`matrix-notify.yml`); CI failure analysis posts to the PR or commit instead
- Retired scripts: `prepare-solti-env.sh`, `solti-init.sh`, `test-matrix.yml`

## [1.0.1] - 2026-04-03

### Added

- Debian 13 (Trixie) support for all roles
- Podman test container for Debian 13 (uut-ct3)
- TESTING.md documentation for all roles

### Changed

- Modernized InfluxDB GPG key handling (removed deprecated apt_key)
- Cloud-init wait in Proxmox prepare uses `--wait` flag
- InfluxDB service now enabled on boot (not just started)

### Fixed

- Duplicate `alloy_filter_cron_noise` variable definition
- Deprecated `ansible_date_time` variable usage (now uses `ansible_facts['date_time']`)
- Undefined variable guard in network diagnostics
- OLDPWD error in run-proxmox-tests.sh script

## [1.0.0] - 2025-01-18

### Initial Release

- Initial release of solti-monitoring collection
- Support for Debian 11/12, Rocky 9, Ubuntu 24
- Roles: alloy, loki, telegraf, influxdb, fail2ban_config, wazuh_agent
- Molecule testing scenarios: podman, proxmox, github
- Comprehensive verification tasks for all roles

### Documentation

- Role READMEs with usage examples
- CLAUDE.md with development context
- Test execution scripts (run-podman-tests.sh, run-proxmox-tests.sh)

[Unreleased]: https://github.com/jackaltx/solti-monitoring/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/jackaltx/solti-monitoring/compare/1.0.1...v1.1.0
[1.0.1]: https://github.com/jackaltx/solti-monitoring/compare/v1.0.0...1.0.1
[1.0.0]: https://github.com/jackaltx/solti-monitoring/releases/tag/v1.0.0
