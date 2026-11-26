# directo's infrastructure

One OVH lab, declared, checked and proven before anything is rented:

| piece | where | what it does |
|---|---|---|
| `topology.nix` | infra/ | the one source of truth: each host's environment, `production` flag, and whether OpenTofu, deploy-rs and CI act on it |
| `hosts.json` | infra/ | the addresses the provider assigned (`nix run .#tf-hosts` writes it from `tofu output`; review and commit it) |
| `tf/state.nix` | infra/ | terranix: the bucket OpenTofu's state lives in; its own state is local, encrypted, committed |
| `tf/lab.nix` | infra/ | terranix: the lab instance, its DNS name, its restic bucket (versioned, object-locked), the binary cache bucket, and narrow S3 users |
| `tf/xty.nix` | infra/ | terranix: production. xty's server only as a data source (read, never managed), and directo's two Cloudflare records, imported and kept |
| `hosts/lab.nix` | infra/ | NixOS: directo as production runs it (HTTPS, agenix, postgres), BIOS-or-UEFI disk, nightly dump + restic, the restore drill |
| `facts.nix` | infra/ | turns the flake into `Facts.bend` (trusted code) |
| `spec/` | repo root | the meaning of each piece, its laws, and their proofs, in Bend 2 (see below) |
| `.github/workflows/infra.yml` | repo root | CI: every gate, and the test that proves each gate can fail |

## What OpenTofu does, and what it doesn't

OpenTofu (terranix writes its JSON) makes **machines, DNS records, buckets
and S3 users**, and writes their addresses back. It does not install the OS
(nixos-anywhere), configure the machine (NixOS), deploy (deploy-rs) or hold
secrets (agenix): `boot_from` is ignored after creation, so an `apply` can
never reinstall a box. Terraform is one line away
(`ipkgs.terraform.withPlugins`), since terranix's JSON is the same for both.

State is in an OVH bucket with versioning, locked by a lock object beside it
(`use_lockfile`), and **encrypted by OpenTofu itself** with a passphrase in
`secrets/infra/tofu-passphrase.age`: `enforced = true`, so an unencrypted
state or plan is refused. The bootstrap config's local state is committed
encrypted.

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
  following it. No other record in the zone is OpenTofu's.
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
```

Run on 2026-11-26: `Plan: 2 to import, 0 to add, 0 to change, 0 to
destroy`, so the declared records match Cloudflare's exactly; plan-check
passed it (deletes nothing). The server read: cx33 in hel1, address
62.238.6.4, **delete and rebuild protection off, Hetzner backups off**.
The import has not been applied.

## The spec (Bend 2, Conal Elliott's denotational design)

Each thing gets a meaning first; every operation is defined by what it does
to that meaning (`spec/Model.bend`), and the laws say what must hold
(`spec/LAWS.bend`, proven in `spec/PROOF.bend`):

| thing | meaning | laws |
|---|---|---|
| pre-deploy checks | config → list of failures | building checks is a monoid homomorphism (`Both` ↦ `++`, `Pass` ↦ `[]`, associative, unit); a deploy passes both checks ⇔ it passes each |
| scope | what the tools act on | the scope rule is silent ⇔ (tofu ++ deploy ++ ci) ∩ production = ∅; and that splits per tool |
| promotion | env → commits it ran | nothing reaches production; a move happens ⇔ it is dev → lab and the commit ran on dev |
| tofu plans | resource → attributes | applying plan(desired, state) to the state gives the desired state, except a kept resource is never deleted |
| ssh access | set of keys | the guard is silent ⇔ live ⊆ new |
| backups | snapshots (age, paths) | fresh distributes over more snapshots (∨) and more paths (∧) |

Then two checks run the model on the real thing:

- `spec/Check.bend`: `M.Check.run(M.Check.all(), facts) == []` on the
  flake's facts. On failure it prints the failure list it computed, each
  failure naming its rule and host.
- `spec/PlanCheck.bend`: on every saved plan, no deleted or replaced address
  is one marked `prevent_destroy`.

**Every gate has a test that must fail**: `FALSE.bend` (a false law),
bad facts (production in OpenTofu and deploy-rs, a shared address, a record
off its host), and a plan that replaces the kept state bucket. Each must be
refused, or CI fails. `--verdict` rechecks every proof with the BendTT
kernel, which has a proof in Lean; "ALL PROOFS CHECK" from `--check-only`
alone is not validity.

**Limits:** the proofs cover the model and the facts handed to it. The Nix
that extracts the facts (`facts.nix`), and OpenTofu, NixOS and the providers
themselves, are trusted.

## Who runs what

| command | who | needs |
|---|---|---|
| `nix flake check`, `nix build .#checks.x86_64-linux.<gate>`, `nix run .#spec` | anyone, CI | nothing |
| `nix run .#tf -- <state\|lab> plan` | a person | the credentials below |
| `nix run .#tf -- <state\|lab> apply` | a person, at a terminal, never CI | a plan that passed plan-check, unchanged since; typing `apply <config>` |
| `nix run .#tf -- lab destroy` | a person | typing `apply lab` after plan-check; the state bucket can't be destroyed from here |
| `nix run .#tf -- lab drift` | a person | exit 2 when the world no longer matches the state |
| `nix run .#tf-hosts` | a person | then review and commit `infra/hosts.json` |
| `nix run .#lab-secrets` | a person | after the lab's first apply: the restic credential, encrypted to the lab |
| `nix run .#lab-install` | a person | typing `install lab`: nixos-anywhere ERASES the instance's disk |
| `nix run .#lab-deploy` | a person | deploy-rs, no auto-rollback (as oasis-infra since 2026-07-07) |
| `nix run .#lab-drill` | a person | a fresh dump and snapshot, a restore into a scratch database, row counts compared |
| `nix run .#cache-push` | a person | signs and uploads Lean, the kernel, OpenTofu and the lab's system |

Credentials, on olimpo only, mode 600, never in the repository or the store:

- `~/ovh-directo-olimpo.env`: `OVH_APPLICATION_KEY`, `OVH_APPLICATION_SECRET`,
  `OVH_CONSUMER_KEY` (or `OVH_CLIENT_ID` and `OVH_CLIENT_SECRET`), and
  `TF_VAR_ovh_project` (the Public Cloud project id). Override with
  `DIRECTO_OVH_ENV`.
- `~/cloudflare-api-token`: a token that may edit DNS in hhefesto.dev.
  Override with `DIRECTO_CF_TOKEN_FILE`.
- `~/.config/directo-infra/state-s3.env`: written by `nix run .#tf -- state creds`.
- `~/.ssh/hetzner_ed25519`: the admin key, which decrypts the agenix secrets
  and logs into the lab. Override with `DIRECTO_AGE_KEY`.

## The lab, in order

Nothing below is run without the owner's OK at that moment.

1. `nix run .#tf -- state plan`, `... state apply`, `... state creds`; commit
   `infra/tf/state/terraform.tfstate` (encrypted).
2. `nix run .#tf -- lab plan`, `... lab apply`; `nix run .#tf-hosts`; commit.
3. `nix run .#lab-secrets`; commit.
4. Check BIOS or UEFI on the instance (`ls /sys/firmware/efi`); the disk
   layout boots either way.
5. `nix run .#lab-install`, then `nix run .#lab-deploy`.
6. `nix run .#lab-drill`: backup, restore, compare.
7. Drift: change something in the OVH console, `nix run .#tf -- lab drift`.
8. `nix run .#cache-push`.
9. `nix run .#tf -- lab destroy`, then `nix run .#tf-hosts` (the address goes;
   commit). The restic bucket refuses deletion while its lock holds (a day):
   run the destroy again after it.

Payments stay off in the lab: its environment has no Stripe or Mercado Pago
key. If they are tested, only their test keys go in `secrets/lab/backend-env.age`.
