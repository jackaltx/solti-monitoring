# shared

Internal task files used by the other roles in this collection. Not a role to apply on its own.

| Path | Used by |
| --- | --- |
| `any/tasks/` | removal by distribution, service-running check |
| `grafana/tasks/` | Grafana package repository (alloy, loki) |
| `influxdb/tasks/` | InfluxData package repository (telegraf, influxdb, influxdb3) |
| `git/` | config versioning before and after a change |

The roles include these with relative paths (`../../shared/...`), so the folder ships with
the collection.
