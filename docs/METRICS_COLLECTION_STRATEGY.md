# Metrics Collection Strategy

## Rule: Alloy = logs, Telegraf = metrics

- **Alloy → Loki**: logs. Journald and log files, classified and labeled (security events,
  mail, DNS, web, VPN), stored for search and long retention.
- **Telegraf → InfluxDB 3**: metrics. Time series for dashboards and trends.

Alloy runs on every host anyway, so collecting metrics with it too is tempting. That was
built (Alloy `stage.metrics` deriving metrics from logs) and reverted: the pipelines were hard
to debug (selector syntax errors appeared only at runtime) and it mixed the log path with the
metrics path. Keep them separate.

## Monitoring Alloy itself

Alloy exposes its own Prometheus metrics on port 12345 (`alloy_custom_args` default:
`--server.http.listen-addr=0.0.0.0:12345`). Telegraf can scrape them:

```yaml
telegraf_scrape_alloy: true
alloy_server_listen_addr: "127.0.0.1:12345"   # scrape target; this is the default
```

Useful series:

- `alloy_build_info`: version
- `alloy_component_controller_running_components`: component health
- `loki_process_dropped_lines_total`: lines dropped while processing
- `loki_write_sent_entries_total`: lines sent to Loki

## Metrics from a service that also logs (example: Bind9)

Three ways to get DNS metrics:

| Option | How | Verdict |
| --- | --- | --- |
| Telegraf `inputs.bind` | Query Bind9's statistics channel | **Use this**: maintained plugin, full stats (queries, cache, zones, memory). Needs `statistics-channels` in `named.conf` (localhost only). |
| Alloy `stage.metrics` | Derive metrics from the logs Alloy already collects | Tried, reverted (see above). |
| LogQL | `sum(rate({service_type="dns", event_type="query"}[5m])) by (query_type)` | Fine for ad-hoc questions; too slow for live dashboards on large log volumes. |

```toml
[[inputs.bind]]
  urls = ["http://localhost:8053/xml/v3"]
  gather_memory_contexts = true
  gather_views = true
```

The same reasoning applies to other services: prefer the service's own metrics interface
through Telegraf, and keep Alloy for its logs.

## Related files

- `roles/telegraf/templates/inputs/prometheus-alloy.conf.j2`: Alloy scraper
- `roles/telegraf/tasks/telegrafd-inputs-setup.yml`: input setup
- `roles/alloy/templates/classifiers/bind9-journal-classifier.alloy.j2`: Bind9 log classifier
