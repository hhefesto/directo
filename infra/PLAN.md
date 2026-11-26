# The devops plan, on directo first (status 2026-11-26)

The owner's goal (2026-11-26): run the plan to completion with directo; then
apply it to xpsoasis (oasis-infra) with the owner's approval. Standing rules:
the owner's OK before any rent, apply, deploy, DNS change, push or delete;
never touch xpsoasis or xesoasis production.

| phase | what | status |
|---|---|---|
| 0 | read only: DNS owners, OVH vs Hetzner prices, the new scope rule written into oasis-infra's HANDOFF | done; oasis-infra `plan-scope` f07397b, local |
| 1 | terranix + OpenTofu configs, topology.nix, hosts.json, encrypted state, the lab's NixOS system, the Bend spec and its gates, CI | done; this branch (`plan-terranix`), local, not pushed |
| 2 | the lab on OVH: bootstrap, apply, install, deploy, restore drill, drift, binary cache, destroy | waiting for OVH credentials and the owner's OK to rent |
| 2b | the deck **directo-devops.hhefesto.dev**, for Flox's Infrastructure & Operations team | built (~/src/directo-devops-site 0a9abe9, local); to rerun with the lab's results; serving it needs an nginx host on xty (enc), a DNS record, and the owner's OK |
| 3 | the same for xpsoasis (oasis-infra): CI evaluating every host, the spec in CI, a scope check, dev and builder under OpenTofu by import, a binary cache, staging on OVH | after phase 2, with the owner's approval; merges need OK (master deploys dev) |
| 3b | the deck **xpsoasis-devops.hhefesto.dev**, also for Flox engineers | after phase 3 |
| 4 | mugen for developers: a pilot on directo first, through a Flox environment; no admin keys, no provider tokens | after Dec 2 |

## Phase 2, step by step

infra/README.md, "The lab, in order". Before step 1 the owner provides:

- an OVH account with a Public Cloud project, and an API credential (OAuth2
  client, or application key + secret + consumer key) in
  `~/ovh-directo-olimpo.env`, mode 600, with `TF_VAR_ovh_project`;
- the OK to rent (a d2-4 in BHS5, about US$0.024 an hour; two days with
  storage under US$3), to create the DNS record directo-lab.hhefesto.dev
  through OpenTofu, and to destroy the lab at the end.

## What is not verified yet

- The OVH provider's behaviour beyond its schema: image and flavor lookups,
  the S3 policies' syntax as OVH accepts it, `use_lockfile` on OVH's S3,
  object lock with governance mode. `tofu validate` passes; `plan` and
  `apply` have not run.
- Whether OVH's instance boots BIOS or UEFI (the disk boots either way).
- The restore drill, the drift test and the cache: written, not run.
