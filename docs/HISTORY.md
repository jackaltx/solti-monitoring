# solti-monitoring: Decisions and Lessons

What was tried, what was kept, what was reversed, and why. Week-by-week history is in the
devlogs; this page keeps only what should shape future changes.

## Alloy = logs, Telegraf = metrics

Alloy was built out for both log classification and metrics collection. The metrics part
(15+ commits) was reverted: `checkpoint: add Alloy metrics implementation documentation`,
then `refactor: remove Alloy metrics attempt, keep Telegraf scraper`. Alloy is logs-only;
Telegraf is the metrics path. Since Alloy is already deployed, using it for everything is the
natural instinct. Don't. See [METRICS_COLLECTION_STRATEGY.md](METRICS_COLLECTION_STRATEGY.md).

The Alloy log collection stayed and is in production: journald classifiers (Bind9, Caddy,
cron, fail2ban, mail, SSH, UFW, WireGuard) and log-file pipelines (Apache, ISPConfig, Caddy,
fail2ban, Gitea, Matrix Synapse). Lessons from writing them:

- Selector quoting: single vs double quotes caused silent failures.
- Selectors can't compare numbers (`{duration>=1}` is a syntax error); filter numbers in
  LogQL at query time instead.
- Regex in selectors needs double-escaped backslashes (`synapse\\\\.storage`), unlike
  `stage.regex`.
- Label names drifted between classifiers; keep them consistent when adding one.

## InfluxDB v2 → v3

v3 was added as a separate `influxdb3` role beside v2, with a short period of writing to both.
v3 is the metrics server; v2 was dropped from the molecule tests on 2026-12-14 (the `influxdb`
role is still in the collection).

Rocky Linux 9 and 10 need a systemd override for `influxdb3-core` (mount namespace failure,
exit 226/NAMESPACE); the role applies it. See
[influxdb3-rocky-namespace-issue.md](influxdb3-rocky-namespace-issue.md).

## Testing

- **Capabilities, not roles.** Tests are grouped by working stack (logs, metrics) so they
  check data flowing between services, not only that each service starts.
- **The 2-minute pause before verify is deliberate.** Metrics pipelines have real latency;
  without it the metrics checks query before Telegraf has delivered anything.
- **VM tests moved from a fixed VM started through the Proxmox API to a fresh clone per run**
  (`proxmox-clone`, `qm` over SSH, 2026-12-14). No API token to keep, and no leftover state.
- **Template selection bug:** the clone step once picked the wrong Debian template (13 for
  12); templates are now matched by name.
- **A verify that failed in its rescue block reported success** twice: once fixed in April 2026,
  and again for InfluxDB v3 after v2 was dropped. Each capability now records its own result,
  and the play fails at the end if any failed.

## Test reporting

Results went from consolidated reports, to Obsidian notes written by each verify file (with an
index script run afterwards), to the current shared code: each capability returns a result, a
standard run record (`run.json`) is written, and the notes and hub pages are generated from it.
The shared code also serves solti-docker and solti-podman. See
[OBSIDIAN_OUTPUT.md](OBSIDIAN_OUTPUT.md).
