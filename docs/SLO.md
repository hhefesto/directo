# directo — Service Level Objectives (SLOs) & Error Budget Policy

This document defines the service-level indicators (SLIs), objectives (SLOs),
measurement windows, and multi-window burn-rate alerts for **directo**
(`directo.hhefesto.dev`) and its Nix binary cache (`cache.hhefesto.dev`) on
`xty`.

## 1. Critical Services & Targets

| Service | SLI | SLO Target | Window | Error Budget |
|---|---|---|---|---|
| **Storefront & API** (`directo.hhefesto.dev`) | Proportion of synthetic probes (`GET /` and `GET /api/products`) returning HTTP 2xx within 2 s | **99.9%** | 30 d rolling | **43.2 min** |
| **API Latency** (`directo.hhefesto.dev/api/products`) | 99th-percentile probe duration (`probe_duration_seconds`) | **< 500 ms** | 30 d rolling | — |
| **Backend Redundancy** (`directo-backend`, `directo-backend-b`) | Both instances answering loopback `GET /api/products` 200 outside a rolling deploy | **>= 1 instance 100%, 2 instances 99.5%** | 30 d rolling | 3.6 h degraded |
| **Binary Cache** (`cache.hhefesto.dev`) | Proportion of probes to `/nix-cache-info` returning HTTP 200 | **99.5%** | 30 d rolling | 3.6 h |
| **Database Backups & DR** (`directo` on PostgreSQL 16) | Nightly dump age + live restore drill (`directo_drill`, 9 tables row count & MD5) | **RPO <= 24 h, RTO <= 10 min, 100% drill pass/differ** | Continuous | 0 missed nights > 26 h |

## 2. Measurement & Burn-Rate Alerting

Metrics are collected on `xty` by Prometheus (`127.0.0.1:9090`, 15 s scrape,
15 d / 512 MiB TSDB cap) scraping `node_exporter`, `systemd_exporter`, and
`blackbox_exporter` (`~/src/enc/xty-observability.nix`):

- **Availability SLI** (recording rule):
  `directo:probe_success:ratio_rate5m = avg_over_time(probe_success{service="directo"}[5m])`
- **Fast-burn alert (page)** — 14.4x error-budget burn (consumes 2% of 30 d budget in 1 h):
  `1 - avg_over_time(probe_success{service="directo"}[5m]) > (14.4 * 0.001)` AND
  `1 - avg_over_time(probe_success{service="directo"}[1h]) > (14.4 * 0.001)`
- **Slow-burn alert (ticket)** — 6x error-budget burn (consumes 5% of 30 d budget in 6 h):
  `1 - avg_over_time(probe_success{service="directo"}[30m]) > (6 * 0.001)` AND
  `1 - avg_over_time(probe_success{service="directo"}[6h]) > (6 * 0.001)`
- **Host & capacity alerts**: `/` > 80% (warn) / 90% (crit), `/boot` > 80%,
  available RAM < 15% (host has 0 swap), TLS certificate expiry < 14 d, any
  co-located systemd unit failed.

## 3. Error Budget Policy

- **Budget healthy (> 25% remaining)**: normal feature & infrastructure releases
  proceed through `directo-roll` and pre-deploy gates.
- **Budget low (<= 25% remaining)** or after any fast-burn incident: pause
  non-essential changes; prioritize reliability fixes and add a regression gate
  with a must-fail test before resuming normal deploys.
- **Zero-downtime deploy standard**: schema changes follow expand-and-contract
  enforced by `server/DEPLOY.bend` (15 proven laws); nginx uses
  `enableReload = true` and `max_fails = 0`; `directo-roll` runs after
  `nginx-config-reload.service`.

## 4. Known Architectural Limits (Tracked Open Engineering Items)

1. **In-memory OAuth CSRF state across two instances**: `server/Main.bend`
   (`sv.own`) keeps pending Google OAuth `state` tokens in per-process memory.
   With two round-robin instances (`3002`, `3012`), `/api/auth/google/login` and
   `/api/auth/google/callback` can land on different instances (~50% failure
   rate). **Planned fix**: move pending OAuth states into a `oauth_states`
   table in PostgreSQL via an expand migration (`V008__oauth_states.sql`).
2. **Process-per-query PostgreSQL model**: `directo-backend` invokes `psql` per
   query. Mitigated today by `TasksMax = 128`, `MemoryMax = 256M`, and nginx
   `/api/` rate limiting (`50 r/s`, burst 100); a role-level
   `ALTER USER directo CONNECTION LIMIT 25;` further protects co-located DBs on
   `xty` (`max_connections = 100`).
3. **No SIGTERM request draining**: `systemctl restart` terminates in-flight
   requests immediately. Safe for idempotent `GET`s (`proxy_next_upstream`),
   but an in-flight `POST /api/orders` or payment webhook could drop during a
   0.5 s instance restart. **Planned fix**: catch SIGTERM in `bend-wire`, stop
   accepting, drain active connections for up to 5 s, then exit.
4. **Backup SSH privilege**: `directo-backup` currently runs over SSH as `root`
   on `xty`. **Planned fix**: dedicated `directo-backup` user with a restricted
   `ForceCommand` wrapper (matching `directo-cache`'s `rrsync` pattern).
