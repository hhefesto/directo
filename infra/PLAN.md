# The devops plan, on directo first (status 2026-11-26)

The owner's goal (2026-11-26): run the plan to completion with directo; then
apply it to xpsoasis (oasis-infra) with the owner's approval. Standing rules:
the owner's OK before any rent, apply, deploy, DNS change, push or delete;
never touch xpsoasis or xesoasis production.

| phase | what | status |
|---|---|---|
| 0 | read only: DNS owners, OVH vs Hetzner prices, the new scope rule written into oasis-infra's HANDOFF | done; oasis-infra `plan-scope` f07397b, local |
| 1 | terranix + OpenTofu configs, topology.nix, hosts.json, encrypted state, the lab's NixOS system, the Bend spec and its gates, CI | done; this branch (`plan-terranix`), pushed 2026-11-26, CI green |
| 2 | the lab on OVH: bootstrap, apply, install, deploy, restore drill, drift, binary cache, destroy | paused (needs renting); what could run on xty and olimpo did (updates below) |
| 2b | the deck **directo-devops.hhefesto.dev**, for Flox's Infrastructure & Operations team | live, served by xty (enc); rerun with xty's results |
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

## Update, 2026-11-26 (the owner's answers)

- "Don't work on OVH now. Use xty for directo." Phase 2 (the OVH lab) is
  paused: nothing rented, nothing applied; the branch stays as it is.
- Backups, the owner's choice: "olimpo pulls a nightly dump from xty over ssh
  into a local restic repo, with a copy on delfos". Done in enc (cfd6ef1,
  pushed): `directo-backup.bend` (12 laws, `--verdict` passes) and its
  timer on olimpo at 02:15, which starts with olimpo's next switch. Run by
  hand: snapshot 176eca4c, drill pass on 9 tables.
- The drill, the owner's choice: "directly against the live
  directo.hhefesto.dev". It restores into `directo_drill` on xty's live
  PostgreSQL, compares every table (rows and md5) with `directo`, and drops
  `directo_drill`; it never writes `directo` itself.
- The deck: "you can publish". https://directo-devops.hhefesto.dev, served by
  xty (enc 33899a1), repo hhefesto/directo-devops-site (private, faf0a3f).
- Open: the copy to delfos (delfos was off); no pruning (deleting old
  snapshots waits for the owner).

## Update, 2026-11-26, later: the lab's steps on xty

What the OVH lab was to show, done on xty where it can be (`infra/tf/xty.nix`,
infra/README.md "xty, directo's production box, in OpenTofu"):

| lab step | on xty | status |
|---|---|---|
| OpenTofu plan, checked | the server read as a data source; directo's two Cloudflare records imported, kept | **run**: `2 to import, 0 to add, 0 to change, 0 to destroy`; plan-check passed |
| addresses from the provider | `tf-hosts xty` wrote xty's address and records into hosts.json; the facts check (`--verdict`) passes on them | **done** |
| apply | writes the import into the encrypted, committed state; changes no record | waits for the owner's OK |
| drift | `tf xty drift` after the apply; the demo edits a record's comment in Cloudflare, sees the plan catch it, and puts it back | waits for the apply and an OK (a DNS edit) |
| install, destroy | not on production | dropped |
| backups, restore drill | enc `directo-backup` | **done** (above); the timer waits for `ns` |
| binary cache | no OVH bucket | open: where (see the report of 2026-11-26) |

Found by the plan: xty has **delete and rebuild protection off**, and
Hetzner's own backups off. Turning delete protection on is a change to
production, so it waits for the owner.

## Update, 2026-11-26, night: "Do everything that doesn't need extra renting"

The owner: "Do everything that doesn't need extra renting. You have xty and
olimpo." Done on xty and olimpo, nothing rented:

| lab step | on xty | status |
|---|---|---|
| apply | the import of directo's two records into the encrypted, committed state (`infra/tf/xty/terraform.tfstate`) | **done**: `2 imported`, then no changes |
| drift | the comment on directo-devops.hhefesto.dev edited by hand in Cloudflare | **done**: `tf xty drift` exit 2 showing the comment; put back; `tf xty refresh` took Cloudflare's new timestamps; exit 0 |
| a record made by OpenTofu | cache.hhefesto.dev, kept | **done**: `1 to add`, applied; hosts.json has three records |
| binary cache | static files on xty (enc `directo-cache.nix`, deployed), signed on olimpo, uploaded by `nix run .#cache-push -- xty` | **done**: 204 paths in the closure, 183 on cache.nixos.org, 21 signed and uploaded (715 MB on xty, Lean 4.34.0 among them); `nix store verify` passes with directo-cache-1 and refuses another key |
| CI on this branch | `.github/workflows/infra.yml` runs on pushes to plan-terranix too, with the cache | **done**: e08826b pushed to github.com/hhefesto/directo (public); run 45936280994 passed, the whole job 74 s; BendTT, bend and OpenTofu came from cache.hhefesto.dev; every gate and must-fail test ran |
| server protection | delete and rebuild protection on xty | **not done**: `~/xty-api-token` is read only (`forbidden`); the owner turns it on in Hetzner's console, or gives a read-write token |
| Hetzner backups | | not done: they cost extra |
| backup timer on olimpo | enc `directo-backup` at 02:15 | waits for the owner's `ns` (needs sudo) |
| copy to delfos | | waits for delfos to be on |

Still waiting for the owner: the xpsoasis phase (3, 3b), and mugen for
developers (4, after Dec 2). The OVH lab (2) needs renting, so it stays
paused.
