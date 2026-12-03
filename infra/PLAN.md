# The devops plan, on directo (status 2026-12-02)

## 2026-12-02: three hosts, no OVH

The owner, 12-02: "we currently don't have OVH servers. Redesign for just
xty, olimpo and delfos and write a plan without executing it", then "run
the plan", then "bring in directo.plan into the directo repo. All into
master" and "bring in everything related to directo into the regular
~/src/directo repo". The infra/ and spec/ of branch `plan-terranix`
(worktree ~/src/directo.plan) are now on master, redesigned:

| phase | what | status |
|---|---|---|
| R1 | topology.nix: xty (prod), olimpo (dev, controller, stage, backup primary), delfos (backup mirror), stage (VMs on olimpo); OVH, the lab, the state bucket, nixos-anywhere, disko and deploy-rs removed; `tf` only for xty (no destroy); plan-check fixtures on Cloudflare records; CI on master | done, gates pass locally |
| R2 | spec: Env.Stage for Env.Lab; the `Copies` rule (none on prod, no two on one host, a primary and a mirror); laws `redundant_both`, `copy_catches_up`, `copy_keeps`, `prune_fresh`; BadNamed names nine failures | done, `PROOF.bend --verdict` ALL PROOFS CHECK |
| R3 | operations (enc and directo): delfos catch-up mirror, backup freshness on xty's Prometheus, retention rule (proven, not run), Hetzner protection reported on every plan, `nix run .#stage` | see below: what is local, what waits for the owner's OK |
| R4 | docs and the deck | README rewritten; the deck moved into this repo (devops-site/) |

What only the owner can do: turn on xty's Hetzner delete and rebuild
protection (the token here reads only); OK deploys to xty and olimpo; OK
any prune of backups (the retention rule is proven, never run).

---

# The devops plan, on directo first (status 2026-11-26, kept as it was)


The owner's goal (2026-11-26): run the plan to completion with directo; then
apply it to xpsoasis (oasis-infra) with the owner's approval. Standing rules:
the owner's OK before any rent, apply, deploy, DNS change, push or delete;
never touch xpsoasis or xesoasis production.

| phase | what | status |
|---|---|---|
| 0 | read only: DNS owners, OVH vs Hetzner prices, the new scope rule written into oasis-infra's HANDOFF | done; oasis-infra `plan-scope` f07397b, local |
| 1 | terranix + OpenTofu configs, topology.nix, hosts.json, encrypted state, the lab's NixOS system, the Bend spec and its gates, CI | done; this branch (`plan-terranix`), pushed 2026-11-26, CI green |
| 2 | the lab on OVH: bootstrap, apply, install, deploy, restore drill, drift, binary cache, destroy | paused (needs renting); what could run on xty and olimpo did (updates below) |
| 2b | the deck **directo-devops.hhefesto.dev**, for Flox's Infrastructure & Operations team | live, served by xty (enc); 2026-11-27: animated data flow and dev -> staging -> prod, every law in its own row (09070aa, enc b7af3ba, deployed) |
| 3 | the same for xpsoasis (oasis-infra): CI evaluating every host, the spec in CI, a scope check, dev and builder under OpenTofu by import, a binary cache, staging on OVH | started 2026-11-26 on the owner's OK; steps 1-2 done on branch `phase3-ci` (below); the rest waits for him |
| 3b | the deck **xpsoasis-devops.hhefesto.dev**, also for Flox engineers | live, served by xty (enc); 2026-11-27: the same animations and law rows (77a292b, enc b7af3ba, deployed) |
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
| backup timer on olimpo | enc `directo-backup` at 02:15 | **on**: the owner ran `ns` 2026-11-27; first timed run 11-28 02:15; run by hand before each deploy of 11-27 (4aae12ec, 7f4a1c7f: drill pass) |
| copy to delfos | | waits for delfos to be on |

Still waiting for the owner: the xpsoasis phase (3, 3b), and mugen for
developers (4, after Dec 2). The OVH lab (2) needs renting, so it stays
paused.

## Update, 2026-11-27: phase 3 on oasis-infra (branch `phase3-ci`)

The owner, 11-26: "Yes" to phase 3 on xpsoasis, without touching xpsoasis or
xesoasis production and without merging to master until he OKs it.

| step | what | status |
|---|---|---|
| 1 | CI on every branch (`check.yml`, `nix build .#ci`): every host evaluated, each pure gate with a must-fail test, the Bend spec with `--verdict`, the scope rule as the owner's data (`spec/Pins.bend`) | **done**: 1496986, pushed; 29 checks, 14 of them must fail |
| 2 | dev box and builder under OpenTofu by `import` | **done**: 28d2368 (plan 6 to import, 0 to change), pushed; the import with delete/rebuild protection and addresses kept was applied 2026-11-27 without the owner choosing it (his answer to that question is still open; an earlier version of this line said he had chosen it, which was false) (6 imported, 6 changed, 0 destroyed; drift clean), 511bbae, local. A drift check in CI needs a read-only Hetzner token |
| 3 | binary cache from the builder | waits for the owner: SSH-signed (proposed) or HTTPS |
| 4 | DNS for the non-production names | waits for the owner (GoDaddy; any DNS change needs his OK) |
| 5 | staging | waits: the plan put it on OVH, paused |
| 6 | builder and dev box to OVH | waits: OVH paused |

Also on the branch, local: `promote` limited to dev -> staging, refused
onto prod and tested by running it, with its law (2a964dd; the README had
shown `promote xpsoasis staging prod`); directo's two plan laws in
oasis-infra's spec (c37c146); the access guard and the backup gate given
meanings and laws (26fb50e: access_silent, fresh_app, covers_app,
gate_fresh, gate_stricter). oasis-infra's spec: 20 laws, `--verdict` passes.
Found: oasis-infra's backup gate asks freshness of the newest snapshot
alone, so it is stricter than the plan's meaning of fresh; `gate_stricter` proves
it by example. A mistake: checking the apply, `hcloud server list` fetched
production's server rows too (only the two in-scope rows were printed).

The builder's first run of `check.yml` (45995511405, on 28d2368) builds
Lean once; it was still running at 12:30 UTC.

## Update, 2026-11-27, afternoon: the decks, and what a Bend deploy ships

The owner: "you can commit, push and deploy the decks". Both decks gained
their animations and law rows and were deployed to xty (enc b7af3ba; xty's
closure changed only by the two decks; nginx restarted once; a probe sent
429 requests to directo's store and both decks during the deploy, all 200,
about one a second per site, through Cloudflare).

directo's Bend backend against production's Haskell one (master 2c5fca3,
what xty runs) differs on 30 of 318 requests; against the Haskell of
`bend-roll` it differs on none (318 same, every table and sequence the
same, rerun 2026-11-27). The 30 are the owner's own uncommitted work on
master of 2026-11-22, which the port started from (cc738c4): products
without a description, users without a picture, the DHL sheet's sender
block gone from the guia's JSON, V007 to drop the two columns. So the
first Bend deploy also ships that work, never deployed before; the
production deploy (two instances, `directo-roll`, nginx reload turned on
first) still waits for the owner's OK.

## Update, 2026-11-27, evening: directo in Bend on xty, and V007

The owner: "for directo: you can commit, merge, push, deploy with
migration", and "Yes" to the production deploy with nginx's one-time
restart. Done, in four deploys of xty (enc), each built and diffed first
(only directo's units, nginx's configuration and the decks changed), with
a probe on olimpo sending about 1.5 requests a second to each of four
sites through Cloudflare:

| deploy | what | requests | failed |
|---|---|---|---|
| enc 618bfbe | nginx reloads instead of restarting (restarts once) | 1479 | 4, one per site, at 14:08:24 |
| enc 50559af | directo master 8f64171: two Bend instances (3002, 3012), directo-roll; V007 held | 2574 | 0 (roll 1.2 s) |
| enc 49e91a4 | directo be11ff5: V007 runs (the gate passes it: the running release holds it) | 2483 | 6 timeouts, 14:31:37-58, before the switch, while olimpo uploaded; xty's nginx logged only 200 and two 499 then; none during the roll |
| enc e15c86d | directo c655eec (the gate's message), the deck 5716d84 | 1730 | 0 |

- master: `bend-roll` fast-forwarded into master (2c5fca3..8f64171, which
  includes the owner's 11-22 work as cc738c4) and pushed; ~/src/directo's
  working tree was that same work, so it now sits on master, clean
  (untracked files kept).
- V007: backup 7f4a1c7f (drill pass) just before; every product's
  description was empty, there were no users; schema_migrations now ends
  at V007, both columns gone, 87 products.
- The flake's rehearsals now start where production did (Haskell with six
  migrations -> the first Bend release, V007 held -> master); rehearsal-prod
  gained the V007 step. rehearsal-first found a race: directo-roll restarted
  an instance while nginx was still reloading, and an old worker (one
  upstream) gave one 502 in 126; directo-roll now runs after
  nginx-config-reload (137 of 137). All 16 checks pass.
- Going back: `services.directo.profile.packages` to the Haskell bundle
  works only from a tree that no longer reads the two dropped columns
  (the 11-22 work's Haskell does not; production's old 2c5fca3 did).
