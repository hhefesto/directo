# directo — Production Runbook (`xty`)

**Host:** `xty` (`62.238.6.4`, Hetzner Cloud `cx33`, NixOS, 8 GB RAM, **0 swap**, 75 GB disk)
**Co-located production workloads on `xty` (DO NOT disrupt):**
`docxty.net` (`expedientes-backend`:3000), `xty-y-dan.net` (`wedding-backend`:3001),
`xpsoasis.hhefesto.dev` (`xpsoasis-backend`:3003), `aaspectra.xpsoasis.hhefesto.dev` (`aaspectra`:3004),
`refl.hhefesto.dev` (`refl`:3007), `mugen.hhefesto.dev` (reverse tunnel :3008),
shared `postgresql` (PostgreSQL 16, :5432, `max_connections = 100`), shared `nginx`.

> **Golden rule:** Never restart `postgresql` or `nginx` unnecessarily during
> directo triage. Never touch `expedientes`, `xpsoasis`, or `wedding` databases
> or units.

---

## 1. Triage: Storefront or API Returning 502 / 5xx / High Latency

1. **Confirm scope** (Cloudflare edge vs origin vs backend):
   ```sh
   curl -sS -D - -o /dev/null https://directo.hhefesto.dev/api/products
   ssh root@62.238.6.4 '
     curl -sS -o /dev/null -w "A(3002): %{http_code} %{time_total}s\n" http://127.0.0.1:3002/api/products
     curl -sS -o /dev/null -w "B(3012): %{http_code} %{time_total}s\n" http://127.0.0.1:3012/api/products
     systemctl is-active nginx postgresql directo-backend directo-backend-b directo-roll
   '
   ```
2. **Inspect Prometheus alerts & probes** (SSH tunnel to loopback-only Prometheus):
   ```sh
   ssh -L 9090:127.0.0.1:9090 root@62.238.6.4
   # Open http://127.0.0.1:9090/alerts and /targets
   ```
3. **Check backend & nginx logs**:
   ```sh
   ssh root@62.238.6.4 '
     journalctl -u directo-backend -u directo-backend-b -u directo-roll -n 60 --no-pager
     tail -n 40 /var/log/nginx/error.log
   '
   ```
4. **If one instance is down and the other serves**: the site is still up
   (`max_fails=0`, `proxy_next_upstream`). Restart ONLY the failed instance:
   ```sh
   ssh root@62.238.6.4 'systemctl restart directo-backend-b'
   ```
5. **If PostgreSQL connection limit or OOM is suspected**:
   ```sh
   ssh root@62.238.6.4 '
     free -m
     dmesg -T | grep -iE "oom|killed process" | tail -10
     runuser -u postgres -- psql -c "SELECT datname, state, count(*) FROM pg_stat_activity GROUP BY 1,2 ORDER BY 3 DESC;"
   '
   ```

---

## 2. `directo-roll` Failed or Refused a Migration

- **Case A — Migration gate refused a contract (`DROP COLUMN`, `SET NOT NULL`, etc.)**:
  Both instances are untouched and continue serving the previous release.
  Fix by splitting into two releases (expand-and-contract):
  1. Release N: stop reading the column and place the migration in `share/directo/held/`.
  2. Release N+1: move the migration to `share/directo/migrations/` (the gate checks that Release N announced it).
- **Case B — One instance failed readiness after 120 s**:
  `directo-roll` exits 1 and **leaves the second instance serving the old release**.
  Check `journalctl -u directo-backend -u directo-backend-b -n 50` and roll back (Section 3).

---

## 3. Safe Rollback (No Auto-Rollback)

`deploy-rs` `magicRollback` is intentionally disabled on `xty` (an earlier slow
SSH reconnect triggered a broken rollback that stopped services). To roll back
to the previous NixOS generation:

```sh
# 1. Inspect generations on xty
ssh root@62.238.6.4 'nix-env -p /nix/var/nix/profiles/system --list-generations | tail -10'

# 2. Switch back to generation <N> (verify schema compatibility first if a contract migration ran!)
ssh root@62.238.6.4 '/nix/var/nix/profiles/system-<N>-link/bin/switch-to-configuration switch'

# 3. Verify all services on xty (not just directo)
ssh root@62.238.6.4 'systemctl --failed --no-pager'
```

> **Schema caution:** Never roll back to a release that reads columns already
> dropped by a contract migration (e.g., pre-V007 code after V007 ran).

---

## 4. Disaster Recovery: Restoring `directo` Database from Backup

- **Backup source:** `olimpo:/home/hhefesto/backups/directo-restic` (copied to `delfos` when online).
- **RPO:** <= 24 h (nightly at 02:15 CST). **RTO:** <= 10 min.

1. **List snapshots on `olimpo`** and choose `<SNAP_ID>` (or `latest`):
   ```sh
   directo-backup status
   ```
2. **Dry-run restore into `directo_drill`** (verifies snapshot integrity without touching live DB):
   ```sh
   directo-backup drill
   ```
3. **Full restore onto `xty`** (maintenance window — stops ONLY `directo` units, never other apps):
   ```sh
   # On olimpo: dump snapshot to local temp file
   RESTIC_PASSWORD_FILE=/run/agenix/directo-backup-restic \
     restic -r /home/hhefesto/backups/directo-restic dump <SNAP_ID> /directo.sql > /tmp/directo-restore.sql

   # Stop only directo backends so no writes race the restore
   ssh root@62.238.6.4 'systemctl stop directo-backend directo-backend-b'

   # Preserve current DB as directo_pre_restore, create fresh directo, load dump
   ssh root@62.238.6.4 'runuser -u postgres -- psql -v ON_ERROR_STOP=1 -c "
     SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '\''directo'\'' AND pid <> pg_backend_pid();
     DROP DATABASE IF EXISTS directo_pre_restore;
     ALTER DATABASE directo RENAME TO directo_pre_restore;
     CREATE DATABASE directo OWNER directo;
   "'
   ssh root@62.238.6.4 'runuser -u postgres -- psql -v ON_ERROR_STOP=1 -d directo' < /tmp/directo-restore.sql
   rm -f /tmp/directo-restore.sql

   # Bring directo back and verify
   ssh root@62.238.6.4 'systemctl start directo-backend directo-backend-b'
   curl -sf https://directo.hhefesto.dev/api/products | jq 'length'
   ```

---

## 5. Host Capacity Triage (`xty` Disk / `/boot` / RAM)

```sh
ssh root@62.238.6.4 'df -h / /boot; du -sh /nix/store /var/log/journal /var/lib/directo-cache /var/lib/postgresql'
```

- **Journal bloated:** `journalctl --vacuum-size=300M` (capped declaratively at `500M` in `xty.nix`).
- **Nix store bloated:** `nix-collect-garbage --delete-older-than 14d` (automated weekly in `xty.nix`; keeps 14 d of rollback generations).
- **`/boot` full (253 MB partition):** `boot.loader.systemd-boot.configurationLimit = 4` prevents this; verify `/boot/EFI/nixos` after garbage collection.

---

## 6. Secret & Cache Signing Key Rotation

- **Application secrets (`agenix`)**:
  Re-encrypt under `~/src/directo/secrets/*.age` (using `agenix -e <file>.age`), commit, update `~/src/enc` flake input, run `nix run .#deploy-xty` (after owner OK). `directo-roll` rolls both instances one at a time to pick up new `EnvironmentFile` / `LoadCredential`.
- **Binary cache signing key (`directo-cache-1`)**:
  Key lives **only on `olimpo`** (never on `xty`). Generate new keypair with `nix-store --generate-binary-cache-key directo-cache-2 ...`, add the new public key to `.github/workflows/infra.yml` alongside `directo-cache-1` (dual-trust window), re-sign & `nix run .#cache-push -- xty`, then retire `directo-cache-1`.
