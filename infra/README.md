# directo's infrastructure

Three machines, declared, checked and proven; nothing rented beyond xty
(the owner, 2026-12-02: "we currently don't have OVH servers. Redesign for
just xty, olimpo and delfos"). The OVH lab of 11-26 is gone from the code;
its job is done by VMs on olimpo (the stage).

| host | what it is | its roles |
|---|---|---|
| **xty** | Hetzner Cloud cx33 (62.238.6.4), 8 GB, 75 GB, always on | **production**: two Bend `directo-backend`s (:3002, :3012) behind nginx, `directo-roll`, PostgreSQL 16, beside the owner's other sites; the binary cache `cache.hhefesto.dev`; loopback Prometheus with SLO alerts. Configured and deployed by ~/src/enc only (`nix run .#deploy-xty`, gated) |
| **olimpo** | the workstation, on the LAN and Tailscale | **controller** (enc's deploy-xty, `cache-push`, `tf`), **stage** (the production-profile VMs: `nix run .#stage`), **first backup copy** (enc's `directo-backup`, 02:15: a dump pulled from xty into restic, restored into a drill database and compared), a LAN Nix cache peer |
| **delfos** | the laptop, often away or asleep | **second backup copy** (restic, mirrored from olimpo whenever it is reachable: enc's hourly `directo-backup mirror` catches up), a LAN Nix cache peer |

The 3-2-1 rule, as far as three machines go: the live database on xty,
a copy on olimpo (another machine, another place: the house), a copy on
delfos (a third machine that travels). The spec's `Copies` rule checks the
copies' placement (none on production, no two on one host, a primary and a
mirror), and the backup laws prove the mirror catches up and pruning never
loses the last good snapshot.

| piece | where | what it does |
|---|---|---|
| `topology.nix` | infra/ | the one source of truth: each host's environment, `production` flag, whether OpenTofu, deploy-rs and CI act on it, and its backup role |
| `hosts.json` | infra/ | xty's address and records (`nix run .#tf-hosts` writes it from `tofu output`; review and commit it) |
| `tf/xty.nix` | infra/ | terranix: xty's server only as a data source (read, never managed; its protection reported), and its four Cloudflare records, kept |
| `facts.nix` | infra/ | turns the flake into `Facts.bend` (trusted code) |
| `spec/` | repo root | the meaning of each piece, its laws, and their proofs, in Bend 2 (see below) |
| `.github/workflows/infra.yml` | repo root | CI: every gate, and the test that proves each gate can fail |

## The stage, on olimpo

What the OVH lab was for (a production-mode directo that is not
production) runs as NixOS VMs on olimpo, rented from nobody:
`nix run .#stage` builds directo's checks `rehearsal` (v1 -> v2 -> a bad
migration refused -> v3, rolled under load), `rehearsal-first` (the first
deploy) and `rehearsal-prod` (production's own profile: a postgres://
DATABASE_URL, md5 auth, DynamicUser, hardening, the admin hash as a
credential). CI evaluates them (`nixos-eval`); olimpo runs them. Promotion
is dev -> stage only; nothing moves to production but a person running
enc's deploy-xty (the laws `never_prod` and `promote_iff`).

## xty, directo's production box, in OpenTofu

The owner, 2026-11-26: "Don't work on OVH now. Use xty for directo." So
`tf/xty.nix` brings what production has into OpenTofu, as far as it can go
without being able to break it:

- **The server is a data source.** OpenTofu reads xty from Hetzner Cloud
  (its address, type, place and protections) and cannot create, change,
  rebuild or delete it; topology.nix keeps xty `tofu = false`, and the scope
  rule still proves no production host is an OpenTofu instance. NixOS on it
  stays ~/src/enc's, deployed by hand.
- **directo's records are resources, imported as they are**:
  directo.hhefesto.dev and directo-devops.hhefesto.dev, each kept
  (`prevent_destroy`, and plan-check refuses a plan that deletes one; the
  check `plan-check-xty-must-fail` proves it would). Each record's address
  is the server's, so if xty ever moved, the plan would show the records
  following it.
- **The binary cache's record is made by OpenTofu**: cache.hhefesto.dev,
  also kept. No other record in the zone is OpenTofu's.
- **The tokens**: `~/xty-api-token` (Hetzner Cloud, xty's own project) and
  `~/cloudflare-api-token`, both mode 600; `nix run .#tf` exports them and
  never prints them.

In order:

```
nix run .#tf -- xty plan       # read only; plan-check checks it
nix run .#tf-hosts -- xty      # xty's address and records into hosts.json
nix run .#tf -- xty apply      # a person: writes the import into the state
                               # (encrypted, committed); changes no record
nix run .#tf -- xty plan       # then: "No changes"
nix run .#tf -- xty drift      # any time: exit 2 when the world moved
nix run .#tf -- xty refresh    # after a drift that is fine (put back by
                               # hand): the world's values into the state
```

Run on 2026-11-26 (the owner: "Do everything that doesn't need extra
renting. You have xty and olimpo"):

1. `Plan: 2 to import, 0 to add, 0 to change, 0 to destroy`, so the
   declared records matched Cloudflare's exactly; plan-check passed it.
   **Applied**: `2 imported`. Then `tf xty drift`: no differences (exit 0).
2. **The drift test**: the comment on directo-devops.hhefesto.dev edited by
   hand in Cloudflare; `tf xty drift` caught it (exit 2, the comment shown
   changing); the comment put back. Cloudflare's own timestamps
   (`modified_on`, `comment_modified_on`) still differed, so drift still
   said exit 2 until `nix run .#tf -- xty refresh` took them into the
   state (it writes the state only); then exit 0.
3. **cache.hhefesto.dev**: `Plan: 1 to add, 0 to change, 0 to destroy`,
   applied, then `tf-hosts xty` (three records in hosts.json) and drift
   exit 0.

The server read: cx33 in hel1, address 62.238.6.4, **delete and rebuild
protection off, Hetzner backups off**. Turning protection on failed: the
token in `~/xty-api-token` is read only (`forbidden`), which is also why
OpenTofu here cannot change the server. Hetzner's backups cost extra (a
share of the server's price), so they stay off; directo's own backups are
enc's `directo-backup`.

## The binary cache, on xty

`https://cache.hhefesto.dev`, key
`directo-cache-1:iE/HQg1DI09LQsWn0Wqwo3szLl6HpJ8MpmLAc9N0bOY=`
(`secrets/keys.nix`; the private half is `secrets/infra/cache-signing-key.age`).

- **What is in it**: what CI would otherwise build: Lean v4.34.0 (Bend's
  `--verdict` kernel), BendTT, bend, OpenTofu with its providers, the infra
  apps. Only the paths cache.nixos.org lacks are uploaded; a client takes
  the rest from there. No check result is in it, so CI's gates always run.
- **Who writes**: a person on olimpo, `nix run .#cache-push -- xty`. It
  signs on olimpo, into a file cache (`~/.cache/directo-nix-cache`), and
  rsyncs the archives, then their `.narinfo` files, to xty as the
  `directo-cache` user, whose one key may only rsync into
  `/var/lib/directo-cache` (rrsync). xty never holds the signing key.
- **Who serves**: nginx on xty (enc's `directo-cache.nix`): static files,
  no listing, `nix-cache-info` fixed with priority 50 (cache.nixos.org
  first).
- **Who reads**: CI (`.github/workflows/infra.yml`), and anyone who adds
  the substituter and trusts the key; a path not signed by it is refused.

The protection is now reported on every `tf xty plan` and `tf xty drift`
(the output `xty_protected`, and a WARNING while it is false). Turning it
on is the owner's: the Hetzner console (Server -> Protection), or
`hcloud server enable-protection xty delete rebuild` with a read-write
token.

## The spec (Bend 2, Conal Elliott's denotational design)

Each thing gets a meaning first; every operation is defined by what it does
to that meaning (`spec/Model.bend`), and the laws say what must hold
(`spec/LAWS.bend`, proven in `spec/PROOF.bend`):

| thing | meaning | laws |
|---|---|---|
| pre-deploy checks | config → list of failures | building checks is a monoid homomorphism (`Both` ↦ `++`, `Pass` ↦ `[]`, associative, unit); a deploy passes both checks ⇔ it passes each |
| scope | what the tools act on | the scope rule is silent ⇔ (tofu ++ deploy ++ ci) ∩ production = ∅; and that splits per tool |
| promotion | env → commits it ran | nothing reaches production; a move happens ⇔ it is dev → stage and the commit ran on dev |
| tofu plans | resource → attributes | applying plan(desired, state) to the state gives the desired state, except a kept resource is never deleted |
| ssh access | set of keys | the guard is silent ⇔ live ⊆ new |
| backups | snapshots (age, paths) | fresh distributes over more snapshots (∨) and more paths (∧); redundant ⇔ the primary and the mirror are each fresh within their own bound |
| mirror copy | the mirror's snapshots ++ the primary's | after a copy, a fresh primary means a fresh mirror (`copy_catches_up`), and a copy never makes the mirror staler (`copy_keeps`) |
| retention | keep the newest n, and every still-good one | pruning never changes freshness, for any n (`prune_fresh`): the last good snapshot is never forgotten |
| backup copies | (host, role) list | the `Copies` rule: none on a production host, no two on one host, a primary and a mirror both present |

Then two checks run the model on the real thing:

- `spec/Check.bend`: `M.Check.run(M.Check.all(), facts) == []` on the
  flake's facts. On failure it prints the failure list it computed, each
  failure naming its rule and host.
- `spec/PlanCheck.bend`: on every saved plan, no deleted or replaced address
  is one marked `prevent_destroy`.

**Every gate has a test that must fail**: `FALSE.bend` (a false law); bad
facts (production in OpenTofu and deploy-rs, a shared address, a record off
its host, both backup copies on production and no mirror), whose nine
failures `BadNamed.bend` names exactly; and plans that replace the cache's
or directo's kept record. Each must be refused, or CI fails. `--verdict`
rechecks every proof with the BendTT kernel, which has a proof in Lean;
"ALL PROOFS CHECK" from `--check-only` alone is not validity.

**Limits:** the proofs cover the model and the facts handed to it. The Nix
that extracts the facts (`facts.nix`; the backup copies are read off
topology.nix, not off enc), and OpenTofu, NixOS and the providers
themselves, are trusted.

## Who runs what

| command | who | needs |
|---|---|---|
| `nix flake check`, `nix build .#checks.x86_64-linux.<gate>`, `nix run .#spec` | anyone, CI | nothing |
| `nix run .#stage` | a person on olimpo | /dev/kvm; runs the three rehearsal VMs |
| `nix run .#tf -- xty plan` | a person | the credentials below; warns while xty's Hetzner protection is off |
| `nix run .#tf -- xty apply` | a person, at a terminal, never CI | a plan that passed plan-check, unchanged since; typing `apply xty` |
| `nix run .#tf -- xty drift` | a person | exit 2 when the world no longer matches the state |
| `nix run .#tf -- xty destroy` | nobody | refused: xty is production and its records are kept |
| `nix run .#tf-hosts` | a person | then review and commit `infra/hosts.json` |
| `nix run .#cache-push` | a person | signs and uploads Lean, the kernel, OpenTofu and the infra apps to cache.hhefesto.dev |
| enc: `nix run .#deploy-xty` | a person | the backup, pure and live gates; the only way anything reaches xty |

Credentials, on olimpo only, mode 600, never in the repository or the store:

- `~/cloudflare-api-token`: a token that may edit DNS in hhefesto.dev.
  Override with `DIRECTO_CF_TOKEN_FILE`.
- `~/xty-api-token`: Hetzner Cloud, xty's project, read only. Override with
  `DIRECTO_HCLOUD_TOKEN_FILE`.
- `~/.ssh/hetzner_ed25519`: the admin key, which decrypts the agenix secrets
  (the OpenTofu state's passphrase, the cache's signing key). Override with
  `DIRECTO_AGE_KEY`.

The OVH credentials (`~/ovh-directo-olimpo.env`, `state-s3.env`) and the
lab's secrets (`secrets/lab/`) are no longer read by anything here.
