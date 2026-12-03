import Base
import ./Doc.bend as D
import ./Nav.bend as N

# The deck: directo's infrastructure, for Flox's Infrastructure & Operations
# team.  Every claim says what kind it is (done, proved, tested, measured,
# claimed, open, lead, decided) and where it comes from; what has not run yet
# says so.

# Where things are quoted from.
def br(+s: String) -> String:
  "directo (github.com/hhefesto/directo), branch plan-terranix at e08826b, " ++ s

def bk(+s: String) -> String:
  "enc (hhefesto's NixOS machines), commit cfd6ef1, " ++ s

def ca(+s: String) -> String:
  "enc (hhefesto's NixOS machines), commit 03a1b12, " ++ s

def rl(+s: String) -> String:
  "directo (github.com/hhefesto/directo), master at c655eec, " ++ s

def dp(+s: String) -> String:
  "enc (hhefesto's NixOS machines), commits 618bfbe, 50559af and 49e91a4, deployed to xty 2026-11-27; " ++ s

def oasis(+s: String) -> String:
  "oasis-infra HANDOFF.md (2026-09-10), " ++ s

def job() -> String:
  "Flox, \"Member of Technical Staff, Infrastructure & Operations\" (jobs.ashbyhq.com/flox/b74cb64c-2fee-4edb-a6ed-fb9aee044ee3)"

def s.title() -> D.Slide:
  D.Slide{"directo · devops · 2026-12-03", "A real store's infrastructure, declared in Nix and proven in Bend", [
    D.P{"directo is a parts store (two Bend backend instances, bend-frp static pages, PostgreSQL 16; ported from Servant and Reflex-DOM) that runs in production on NixOS. This deck is its infrastructure work: zero-downtime rolling deploys, verified nightly backups, a self-hosted signed Nix binary cache, an OVH lab declared with terranix and OpenTofu, secrets in agenix, Prometheus SLO alerting, and 41 Bend laws rechecked by a Lean-verified kernel."},
    D.Cards{[
      D.Card{"2574 / 2574", "live requests answered during the Bend rolling deploy on xty (1.2 s roll, 0 errors)", D.KMeasured{}, dp("probe logs, 2026-11-27")},
      D.Card{"74 s", "full CI run with self-hosted signed Nix binary cache (down from ~30 min building Lean)", D.KMeasured{}, "github.com/hhefesto/directo/actions/runs/45936280994"},
      D.Card{"41", "formal laws proven in Bend and rechecked by BendTT's Lean-verified kernel (--verdict)", D.KProved{}, "spec/PROOF.bend, directo-backup.bend, server/DEPLOY_PROOF.bend"},
      D.Card{"5 / 5", "consecutive automated nightly backups + live restore drills passing 9/9 tables, each copied to delfos", D.KMeasured{}, bk("olimpo journalctl 2026-11-29..12-03")}]},
    D.Claim{D.KDone{}, "Declared, built and checked: the OpenTofu configs, the lab's NixOS system, the spec and its proofs, every gate and its must-fail test.", br("infra/ and spec/")},
    D.Claim{D.KOpen{}, "Not run yet: the OVH lab itself, paused by the owner on 2026-11-26 (it needs renting). Nothing is rented.", br("infra/README.md, \"The lab, in order\"")},
    D.Claim{D.KMeasured{}, "Run instead on the machines already there, xty (production) and olimpo: zero-downtime Bend deploys (slides 4-5); automated nightly backups with live restore drills (slide 19); OpenTofu on production with import and drift caught (slide 20); a signed binary cache that CI reads (slide 21); SLOs, runbooks and Prometheus observability (slide 22). With more servers, the topology it would grow into: slide 6.", br("infra/PLAN.md, 2026-11-26..12-02")},
    D.Note{"Each claim is marked: done (built, in a branch), proved (Bend's checker and the BendTT kernel accept it), tested (a check that runs), measured, claimed (a document says so), open, lead (proposed), decided. Animated diagrams: slides 3, 4, 5, 6 and 21. Keys: → or space for next, ← back, a for all slides."}]}

def s.shape() -> D.Slide:
  D.Slide{"The shape", "One source of truth, four tools that read it", [
    D.Pre{"infra/topology.nix ──┬── terranix ──► OpenTofu JSON ──► OVH instance, DNS, buckets, S3 users\n                     │                                   │ tofu output\n                     │                                   ▼\n                     │                            infra/hosts.json (reviewed, committed)\n                     ├── nixosConfigurations.lab ◄────────┘ (the address)\n                     ├── deploy.nodes.lab (deploy-rs)\n                     └── infra/facts.nix ──► Facts.bend ──► spec/Check.bend (the rules, by the kernel)"},
    D.Tbl{["host", "environment", "production", "OpenTofu", "deploy-rs", "CI"], [
      ["xty", "prod", "yes", "reads it; keeps its 2 records", "no", "no"],
      ["olimpo", "dev", "no", "no", "no", "no"],
      ["lab (OVH BHS5, d2-4)", "lab", "no", "yes", "yes", "yes"]],
      br("infra/topology.nix")},
    D.Claim{D.KDone{}, "No address is typed by hand: the provider assigns it, `nix run .#tf-hosts` writes it to hosts.json from `tofu output`, and the flake reads it. Production is declared so a check can prove nothing here makes, builds or deploys it.", br("infra/topology.nix, infra/default.nix")}]}

def s.flow() -> D.Slide:
  D.Slide{"Data flow", "Where a customer's order goes, and how it is kept", [
    D.Anim{"flow", 4n, 2n, [], [
      D.Stop{0n, 0n, "a customer", "a browser, a phone", D.ZWorld{}},
      D.Stop{1n, 0n, "nginx", "xty: TLS, the pages", D.ZProd{}},
      D.Stop{2n, 0n, "directo-backend", "Bend, two instances", D.ZProd{}},
      D.Stop{3n, 0n, "PostgreSQL 16", "xty: database directo", D.ZData{}},
      D.Stop{3n, 1n, "directo_drill", "xty: a scratch database", D.ZGate{}},
      D.Stop{2n, 1n, "olimpo", "a restic repository", D.ZData{}},
      D.Stop{1n, 1n, "delfos", "a copy of that repo", D.ZData{}}], [
      D.Hop{0n, 1n, "HTTPS", "A customer opens directo.hhefesto.dev: nginx on xty answers over TLS and serves the store's pages, built ahead of time, as static files.", D.Lands{}},
      D.Hop{1n, 2n, "/api", "The pages' calls under /api go through nginx to directo-backend: since 2026-11-27 two instances of the Bend backend (3002, 3012); nginx passes a request one of them refuses to the other (slides 4-5).", D.Lands{}},
      D.Hop{2n, 3n, "SQL", "The backend reads the catalogue and writes orders, users and sessions in PostgreSQL 16, database directo, on the same machine.", D.Lands{}},
      D.Hop{3n, 5n, "pg_dump", "Nightly at 02:15 (olimpo's timer): olimpo runs `pg_dump directo` on xty over ssh, which only reads the live database, and restic keeps it as a snapshot.", D.Lands{}},
      D.Hop{5n, 4n, "restore", "The drill restores the newest snapshot into directo_drill, a database of its own beside directo, never into directo itself.", D.Lands{}},
      D.Hop{4n, 3n, "rows, md5", "Every table of both is read, its row count and an md5 of all its rows: pass, differ (written since the dump) or fail. Then directo_drill is dropped.", D.Lands{}},
      D.Hop{5n, 6n, "restic copy", "Every snapshot delfos lacks is copied to it when it is up. Nothing is pruned: forgetting a snapshot deletes a backup.", D.Lands{}}],
      bk("directo-backup.bend; xty.nix")},
    D.Claim{D.KMeasured{}, "The drill ran by hand on 2026-11-26 (snapshot 176eca4c) and before each of 2026-11-27's deploys (4aae12ec, 7f4a1c7f), then automatically at 02:15 CST on 5 consecutive nights (2026-11-29..12-03, latest 6ea73711): pass on all 9 tables every time, each night's snapshot copied to delfos (latest f955d2c8), and since 2026-12-02 an hourly catch-up copies whatever delfos missed while it was off.", bk("olimpo journalctl -u directo-backup")}]}

def s.envs() -> D.Slide:
  D.Slide{"Dev, staging, prod", "How a change reaches the store, and where it is stopped", [
    D.Anim{"envs", 4n, 3n,
      [D.Band{0n, 2n, "dev", D.ZDev{}}, D.Band{2n, 1n, "staging", D.ZStage{}}, D.Band{3n, 1n, "prod", D.ZProd{}}], [
      D.Stop{0n, 0n, "a change", "a branch of directo", D.ZDev{}},
      D.Stop{1n, 0n, "olimpo", "nix flake check", D.ZDev{}},
      D.Stop{1n, 1n, "CI on GitHub", "the same gates, no keys", D.ZGate{}},
      D.Stop{2n, 0n, "VM rehearsal", "production mode, load", D.ZStage{}},
      D.Stop{2n, 1n, "OVH lab", "declared; paused", D.ZStage{}},
      D.Stop{3n, 0n, "xty", "directo.hhefesto.dev", D.ZProd{}},
      D.Stop{3n, 1n, "migrations gate", "expand, or announced", D.ZGate{}},
      D.Stop{3n, 2n, "directo-roll", "one instance at a time", D.ZProd{}}], [
      D.Hop{0n, 1n, "commit", "On olimpo (dev), `nix flake check` runs every gate: the laws, rechecked by the kernel (--verdict), and each gate fed the defect it is there for, which it must refuse.", D.Lands{}},
      D.Hop{1n, 2n, "push", "A pushed branch runs the same gates in CI, in 74 s with the binary cache. CI holds no provider token, no agenix identity and no ssh key: it can check, never act.", D.Lands{}},
      D.Hop{1n, 4n, "promote", "promote moves a commit only from dev to the lab, and only one that ran on dev (promote_iff). The lab is declared but paused, nothing is rented: this move has not run.", D.Lands{}},
      D.Hop{1n, 3n, "build", "Staging today is a NixOS VM on olimpo, in production mode, under load: each of xty's deploys first ran there. Last rehearsal: the Bend backend taking over from the Haskell one, 132 of 132 answered; then V007, 84 of 84.", D.Lands{}},
      D.Hop{4n, 5n, "promote", "Nothing promotes onto production: for every history, source and commit, promote to prod gives nothing (never_prod). xty changes only when a person deploys it.", D.Refused{}},
      D.Hop{3n, 5n, "deploy-xty", "A person runs deploy-xty once pre-deploy-xty passes on the built system. 2026-11-27, on the owner's OK: nginx's reload turned on, then the Bend backend, then V007.", D.Lands{}},
      D.Hop{5n, 6n, "migrations", "On the switch nginx reloads instead of restarting, and the new migrations meet a gate: adding passes; dropping or tightening a column is refused unless the release before announced it.", D.Lands{}},
      D.Hop{6n, 7n, "restart", "directo-roll restarts the two instances one at a time, each only while the other answers, and is done within 8 looks with the site up at every look (roll_converges).", D.Lands{}}],
      br("infra/topology.nix, spec/Model.bend") ++ "; " ++ rl("server/Roll.bend, flake.nix")},
    D.Claim{D.KTested{}, "Rehearsed in a NixOS VM in production mode, as xty runs directo: while the two Bend instances rolled, 132 of 132 requests were answered and nginx did not restart; V007's deploy after it, 84 of 84. Turning nginx's reload on restarts it once: that cost 10 of 129 requests, once.", rl("checks.rehearsal-prod")},
    D.Claim{D.KMeasured{}, "On xty, 2026-11-27, four sites probed from olimpo through Cloudflare, each about 1.5 times a second (an outage shorter than that can slip through): turning nginx's reload on cost one moment, 4 of 1479 requests (one per site, all at 14:08:24); the Bend deploy, 2574 of 2574 answered (directo-roll swapped both instances in 1.2 s); V007's, 2477 of 2483, every request during the roll answered, but 6 timed out half a minute before it, while olimpo uploaded the new system: xty's nginx logged only 200s then, and two the client had given up on (499), so most likely olimpo's own uplink, not proven.", dp("probe logs")},
    D.Claim{D.KMeasured{}, "The Bend backend answers as the Haskell one of the same tree does: 318 of 318 requests, every table and sequence the same. The 30 that differed from production's Haskell were the owner's own unreleased work of 2026-11-22 (no product description, no profile picture, the DHL sender), which this deploy released.", rl("server/test/compare.sh, run 2026-11-27")},
    D.Claim{D.KDone{}, "V007, which drops two columns, was held back in the first Bend deploy and ran in the next, the gate letting it through because the running release held it. Every product's description was empty and there were no users; a backup (7f4a1c7f, drill pass) was taken just before.", "the owner, 2026-11-27: \"Hold it back to a later deploy, after the Bend backend has run\"; then \"deploy with migration\""}]}

def s.roll() -> D.Slide:
  D.Slide{"Zero-downtime deploy", "Two Bend instances behind nginx, gated by expand-and-contract SQL", [
    D.Anim{"roll", 4n, 3n,
      [D.Band{0n, 1n, "edge", D.ZWorld{}}, D.Band{1n, 2n, "xty · live instances", D.ZProd{}}, D.Band{3n, 1n, "deploy control", D.ZGate{}}], [
      D.Stop{0n, 1n, "nginx", "enableReload, max_fails=0", D.ZProd{}},
      D.Stop{1n, 0n, "instance A", ":3002 · Bend", D.ZProd{}},
      D.Stop{1n, 2n, "instance B", ":3012 · Bend", D.ZProd{}},
      D.Stop{2n, 1n, "PostgreSQL 16", "database directo", D.ZData{}},
      D.Stop{3n, 0n, "directo-roll", "Roll.bend · 15 laws", D.ZGate{}},
      D.Stop{3n, 1n, "migration gate", "Deploy.bend · SQL", D.ZGate{}},
      D.Stop{3n, 2n, "directo-migrate", "expand / held", D.ZGate{}}], [
      D.Hop{0n, 1n, "GET /api (A)", "Under normal load and while B restarts, nginx forwards traffic to instance A with zero retries dropped (max_fails=0, proxy_next_upstream).", D.Lands{}},
      D.Hop{4n, 5n, "unannounced DROP", "An unannounced DROP COLUMN or SET NOT NULL is refused before migrate runs; both live instances stay up untouched.", D.Refused{}},
      D.Hop{5n, 6n, "expand / held OK", "An expansion (nullable column) or a contract held by the running release (V007) passes the gate to directo-migrate.", D.Lands{}},
      D.Hop{6n, 3n, "SQL migrate", "directo-migrate applies the new SQL once against PostgreSQL 16 while both old instances keep serving.", D.Lands{}},
      D.Hop{4n, 2n, "restart B", "directo-roll restarts B first, polls 127.0.0.1:3012/api/products until 200 (120 s cap), and never touches A until B answers.", D.Lands{}},
      D.Hop{0n, 2n, "GET /api (B)", "Once B answers 200 on the new release, nginx routes live traffic to B while A restarts.", D.Lands{}},
      D.Hop{4n, 1n, "restart A", "directo-roll restarts A, verifies 200 on :3002, and writes STATE/bundle: 2574/2574 live requests, 0 errors (1.2 s roll).", D.Lands{}},
      D.Hop{1n, 3n, "SQL queries", "Both instances now run the new release against PostgreSQL 16 (roll_converges: done within 8 looks, site up at every look).", D.Lands{}}],
      rl("server/Roll.bend, server/DEPLOY.bend, nixosModules/default.nix")},
    D.Claim{D.KTested{}, "Every ordering bug was caught in NixOS VM rehearsals before production: nginx restart (11/125 dropped) -> enableReload=true; default max_fails (38/101 502s) -> max_fails=0; reload race (1/126 502) -> After=nginx-config-reload.service.", rl("checks.rehearsal-first, checks.rehearsal-prod")}]}

def s.topology() -> D.Slide:
  D.Slide{"With more servers: dev, staging, prod", "The topology directo would grow into, and the path a change takes through it (not built)", [
    D.Anim{"topology", 6n, 3n,
      [D.Band{0n, 1n, "dev", D.ZDev{}}, D.Band{1n, 1n, "CI · build", D.ZGate{}}, D.Band{2n, 1n, "staging · restore", D.ZStage{}},
       D.Band{3n, 1n, "release · ops", D.ZGate{}}, D.Band{4n, 2n, "prod · private network", D.ZProd{}}], [
      D.Stop{0n, 0n, "a change", "a branch, a pull request", D.ZDev{}},
      D.Stop{0n, 1n, "dev server", "a preview per PR", D.ZDev{}},
      D.Stop{1n, 0n, "CI runners", "every gate, no keys", D.ZGate{}},
      D.Stop{1n, 1n, "builder + cache", "builds once, signs", D.ZGate{}},
      D.Stop{2n, 0n, "staging", "same closure, 2 instances", D.ZStage{}},
      D.Stop{2n, 1n, "staging PG16", "rebuilt every night", D.ZData{}},
      D.Stop{2n, 2n, "offsite backups", "storage box + delfos", D.ZData{}},
      D.Stop{3n, 0n, "release gate", "a person OKs one hash", D.ZGate{}},
      D.Stop{3n, 1n, "monitoring", "Prometheus, alerts", D.ZGate{}},
      D.Stop{4n, 0n, "load balancer", "TLS, health checks", D.ZProd{}},
      D.Stop{4n, 1n, "app-1", "Bend ×2, directo-roll", D.ZProd{}},
      D.Stop{5n, 1n, "app-2", "Bend ×2, directo-roll", D.ZProd{}},
      D.Stop{4n, 2n, "db-1", "PostgreSQL 16 primary", D.ZData{}},
      D.Stop{5n, 2n, "db-2", "streaming replica", D.ZData{}},
      D.Stop{5n, 0n, "customers", "directo.hhefesto.dev", D.ZWorld{}}], [
      D.Hop{14n, 9n, "HTTPS", "Customers reach one public entry point, a load balancer (Hetzner's, or Cloudflare's) that ends TLS and health-checks every app server; DNS names it, not a machine.", D.Lands{}},
      D.Hop{9n, 10n, "/api", "It sends each request to a healthy app server, app-1 or app-2; each still runs two Bend instances under directo-roll, as xty does today. Losing a whole server leaves the other answering.", D.Lands{}},
      D.Hop{14n, 11n, "direct", "Nothing else is public: the app and database servers sit on a private network, so a request straight to app-2 is dropped by the firewall.", D.Refused{}},
      D.Hop{10n, 12n, "SQL", "Both app servers use one primary, db-1. Sessions and orders already live in PostgreSQL; the OAuth CSRF state, now in each instance's memory, moves there too (V008, an expand migration), so any server can finish any login.", D.Lands{}},
      D.Hop{12n, 13n, "WAL", "db-2 follows db-1 by streaming replication. If db-1 is lost, db-2 is promoted (by a person first; automatically, with Patroni, later): minutes, not a restore.", D.Lands{}},
      D.Hop{12n, 6n, "pg_dump, WAL", "Backups leave production: the nightly dump (as today) plus continuous WAL archiving for point-in-time recovery, into the storage box and mirrored to delfos. A replica copies mistakes; a backup does not.", D.Lands{}},
      D.Hop{0n, 2n, "push", "A push runs every gate in CI: nix flake check, the Bend laws with --verdict, each gate's must-fail test. CI holds no deploy key: it can check, never act.", D.Lands{}},
      D.Hop{2n, 3n, "green", "On green, the builder builds each environment's NixOS closure once and signs it into the binary cache; every server below pulls and verifies the same store paths.", D.Lands{}},
      D.Hop{3n, 1n, "preview", "Each pull request gets its own preview on the dev server (pr-N.dev), with a seeded throwaway database, removed when the PR closes.", D.Lands{}},
      D.Hop{3n, 4n, "merge", "A merge to master deploys that same closure to staging on its own, through the migration gate and directo-roll exactly as production runs them.", D.Lands{}},
      D.Hop{6n, 5n, "restore", "Every night staging's database is rebuilt from the newest backup, personal data scrubbed: the restore drill runs daily, and staging tests on data shaped like production's.", D.Lands{}},
      D.Hop{4n, 7n, "promote", "When staging is green (smoke tests, load, the migrations on yesterday's data), a person approves that exact closure hash for production; nothing is rebuilt, and only what ran on staging can be promoted.", D.Lands{}},
      D.Hop{7n, 10n, "roll app-1", "The rollout takes app-1 out of the load balancer, switches it to the new closure (migrations through the gate: expand, or announced), waits for its health check, and puts it back.", D.Lands{}},
      D.Hop{10n, 11n, "then app-2", "Only when app-1 serves healthy on the new release does app-2 follow: directo-roll's rule, one instance at a time, one level up, one server at a time.", D.Lands{}},
      D.Hop{8n, 7n, "burn alert", "Monitoring runs off the production servers, so it still alerts when they are down. If the SLO burn-rate alert fires mid-rollout, the gate stops: app-2 keeps the old release, app-1 goes back to its previous generation.", D.Lands{}}],
      "a proposal (2026-12-03), from directo's infra/PLAN.md and docs/SLO.md; nothing on this slide is rented or built"},
    D.Tbl{["servers", "what they run", "why apart"], [
      ["dev: 1", "a preview per pull request", "a laptop is not an environment; reviewers click a URL"],
      ["CI · build: 1, plus hosted CI", "the builder and its signed binary cache", "build once, sign once; CI keeps no keys"],
      ["staging: 1 or 2", "the same closure as prod, two Bend instances, PostgreSQL rebuilt nightly from backup", "a release and its migrations run on yesterday's real data before customers see them"],
      ["prod: load balancer + 2 app + 2 database", "app-1, app-2 (Bend ×2 each); db-1 primary, db-2 replica", "any one server can fail and the store answers"],
      ["ops: 1, plus storage", "Prometheus, Grafana, Alertmanager; restic in a storage box, mirrored to delfos", "alerts and backups must outlive the servers they watch"]],
      "a proposal (2026-12-03)"},
    D.Claim{D.KLead{}, "Not built: directo runs on xty alone today (slides 3-5). What carries over unchanged: the gates and their laws, directo-roll, the migration gate, the backup and its drill, the signed cache, topology.nix with its rules (distinct hosts; no two backup copies on one host).", "directo infra/PLAN.md and infra/topology.nix (master 1e0575c)"},
    D.Claim{D.KLead{}, "What more servers buy: losing one machine no longer takes the store down. What they do not: a bad release or migration would reach both app servers alike; that is what staging, the release gate and the one-server-at-a-time roll are for, and backups are still needed.", "a proposal (2026-12-03)"}]}

def s.where() -> D.Slide:
  D.Slide{"Where Terraform, and where not", "OpenTofu makes things; Nix decides what runs on them", [
    D.Tbl{["concern", "tool", "why"], [
      ["machines, DNS records, buckets, S3 users", "OpenTofu (JSON from terranix)", "a reviewed plan instead of a console click; drift is visible"],
      ["the OS install", "nixos-anywhere", "an apply can never reinstall a box: boot_from is ignored after creation"],
      ["what runs on the machine", "NixOS", "one closure, built and evaluated before any deploy"],
      ["deploying it", "deploy-rs", "auto-rollback off, as oasis-infra since an outage it caused"],
      ["secrets", "agenix", "OpenTofu's state holds plain values; secrets never go there"]],
      br("infra/tf/lab.nix, infra/hosts/lab.nix")},
    D.Claim{D.KDecided{}, "OpenTofu runs the configs, through terranix; Terraform itself is one line away, since terranix's JSON is the same for both.", "the owner's answer of 2026-11-26 (terranix, OpenTofu or Terraform)"},
    D.Claim{D.KTested{}, "All three configs validate offline against the providers' own schemas (ovh/ovh 2.15.0, cloudflare 5.21.1, hcloud 1.66.0, OpenTofu 1.12.3): `tofu validate`, with the providers from the Nix store.", br("checks.tf-validate")}]}

def s.state() -> D.Slide:
  D.Slide{"State", "Encrypted by OpenTofu, locked, versioned, bootstrapped once", [
    D.Ul{[
      "The lab's state lives in an OVH bucket (S3 API), locked with a lock object beside it (`use_lockfile`, no DynamoDB), in a bucket with versioning on: a bad apply can be rolled back.",
      "OpenTofu encrypts state and plans itself (pbkdf2 key, AES-GCM), `enforced = true`: an unencrypted state or plan is refused. The passphrase is an agenix secret, decrypted only at a person's terminal.",
      "A tiny bootstrap config makes that bucket and a credential limited to it; its own state is local, encrypted, and committed.",
      "Kept resources carry `prevent_destroy`, and a Bend check refuses any saved plan that deletes one (slide 15)."]},
    D.Claim{D.KDone{}, "Configured as above; not applied yet.", br("infra/tf/state.nix, infra/tf/lab.nix, infra/default.nix (the tf app)")}]}

def s.meaning() -> D.Slide:
  D.Slide{"Denotational design", "Each thing gets a meaning first; operations are defined by what they do to it", [
    D.Tbl{["thing", "meaning", "law"], [
      ["pre-deploy checks", "config → list of failures", "building checks is a monoid homomorphism: Both ↦ ++, Pass ↦ []; passing both ⇔ passing each"],
      ["scope", "what the tools act on", "the scope rule is silent ⇔ (tofu ++ deploy ++ ci) ∩ production = ∅, and that splits per tool"],
      ["promotion", "environment → commits it ran", "nothing reaches production; a move happens ⇔ it is dev → lab and the commit ran on dev"],
      ["OpenTofu plans", "resource → attributes", "applying plan(desired, state) gives the desired state, except a kept resource is never deleted"],
      ["ssh access", "a set of keys", "the guard is silent ⇔ every live key survives"],
      ["backups", "snapshots (age, paths)", "freshness distributes over more snapshots (or) and more paths (and)"]],
      br("spec/Model.bend, spec/LAWS.bend")},
    D.Claim{D.KClaimed{}, "The method is Conal Elliott's: a type's meaning is a mathematical object, and each instance must agree with its meaning's (\"type class morphisms\").", "Conal Elliott, \"Denotational design with type class morphisms\" (2009)"}]}

def s.proved() -> D.Slide:
  D.Slide{"Proved", "Fourteen laws, by Bend's checker and again by the BendTT kernel", [
    D.Cards{[
      D.Card{"14", "laws in spec/LAWS.bend, each with its proof (and 16 lemmas)", D.KProved{}, br("spec/PROOF.bend")},
      D.Card{"0", "tactics: a proof is a Bend def; induction is recursion, rewriting is %e", D.KDone{}, br("spec/PROOF.bend")},
      D.Card{"--verdict", "rechecks every proof with a kernel that has a proof in Lean", D.KClaimed{}, "Bend 2.0.39 guide, \"Laws and Proofs\""}]},
    D.Pre{"$ nix build .#checks.x86_64-linux.spec\ndirecto-spec> ALL PROOFS CHECK"},
    D.Claim{D.KProved{}, "Among them: check_assoc, passes_both, scope_meaning, scope_split, never_prod, promote_iff, plan_converges, plan_safe, access_silent, fresh_app, covers_app.", br("spec/LAWS.bend")},
    D.Claim{D.KTested{}, "`--check-only` alone is not validity: the gate runs `--verdict`, and a law false on purpose (FALSE.bend) must be refused, or CI fails.", br("checks.spec, checks.spec-must-fail")},
    D.Note{"Each law, what it says and how it protects the store: the next three slides (these fourteen, then the backup's twelve and the deploy's fifteen)."}]}

# What each law protects, as a table: the law, what it says, what it keeps
# from happening to the site.
def laws.head() -> List<&2, String>:
  ["law", "it says", "how it protects the site"]

def s.laws.spec() -> D.Slide:
  D.Slide{"Laws · 1 of 3 · the infrastructure", "Fourteen laws: what each says, and what it keeps from happening", [
    D.Tbl{laws.head(), [
      ["`check_pass`", "The empty check reports no failure, on any facts.", "The pre-deploy check is built from parts; a part that checks nothing can neither invent a failure nor hide one."],
      ["`check_both`", "Two checks run together report the first one's failures, then the second's.", "Combining gates never drops a failure: whatever one gate refuses, the combined check refuses too."],
      ["`check_assoc`", "How checks are grouped does not change what they report.", "Regrouping the gates in the flake, a refactor, cannot change a verdict."],
      ["`check_unit`", "Adding the empty check to a check changes nothing.", "A placeholder gate is harmless: it blocks nothing and lets nothing through by itself."],
      ["`passes_both`", "A deploy passes two checks together exactly when it passes each one.", "No gate is skipped by being combined: one failing gate stops the whole deploy."],
      ["`scope_meaning`", "The scope rule is silent exactly when nothing OpenTofu declares, deploy-rs deploys or CI builds is a production host.", "xty cannot be rebuilt by OpenTofu or deployed by automation by mistake: the rule fires whenever a tool's targets reach production, and only then, so it has no false alarms to learn to ignore."],
      ["`scope_split`", "Being off production for the three tools at once is being off it for each.", "One tool on production is enough to fail; a tool checked alone is checked as strictly as all three."],
      ["`never_prod`", "Promoting to production gives nothing, for every history, source and commit.", "No pipeline can move a commit onto xty: production changes only when a person deploys it."],
      ["`promote_iff`", "A promotion happens exactly when it goes dev → lab and the commit ran on dev.", "The lab only receives commits that already ran on dev, by the one route; a commit nobody ran cannot move on."],
      ["`plan_converges`", "Applying a plan to the state gives the desired state, but for kept resources.", "After an apply the machines and records are the declared ones: nothing half applied, no drift left behind."],
      ["`plan_safe`", "No plan deletes a resource marked kept (`prevent_destroy`).", "The state bucket and the store's DNS records (directo.hhefesto.dev) cannot be deleted by any plan, even one computed from a wrong config; the Bend plan check refuses such a saved plan before `apply`."],
      ["`access_silent`", "The ssh access guard reports nothing exactly when every live key is still in the new configuration.", "A deploy that would lock a person out, as one did on xpsoasis's machines, is always reported; silence means no live key is lost."],
      ["`fresh_app`", "Two sets of snapshots together are fresh exactly when one of them is.", "More snapshots (another night, another copy) never make a good backup look stale, and a pile of stale ones never adds up to a fresh one."],
      ["`covers_app`", "A snapshot covers two lists of paths exactly when it covers each.", "Declaring one more path to back up only makes the bar higher: a snapshot missing any declared path does not count."]],
      br("spec/LAWS.bend, spec/Model.bend")},
    D.Claim{D.KProved{}, "All fourteen, for every input: ALL PROOFS CHECK with `--verdict` (rerun 2026-11-27).", br("spec/PROOF.bend")}]}

def s.laws.backup() -> D.Slide:
  D.Slide{"Laws · 2 of 3 · the backup", "Twelve laws that keep the drill off the live database", [
    D.Tbl{laws.head(), [
      ["`drill_not_live`", "The drill's database is not the live one.", "A restore cannot land on directo: restoring over it would erase the orders written since the dump."],
      ["`drop_names_the_drill`", "The one drop sent to xty is `dropdb --if-exists directo_drill`, word for word.", "The only destructive command the drill runs on the server names its scratch database."],
      ["`create_names_the_drill`", "The create is `createdb directo_drill`.", "The drill works in a database of its own, made fresh each time."],
      ["`load_into_the_drill`", "The restore is `psql` into directo_drill with ON_ERROR_STOP.", "The snapshot is written only into the drill, and a broken restore stops instead of half loading."],
      ["`dump_reads_live`", "The command on the live database is `pg_dump directo`.", "Backing up only reads production; it never writes it."],
      ["`same_rows_pass`", "The same tables with the same rows: pass.", "A good backup is recognised as one."],
      ["`written_since_differs`", "The same tables, some rows changed: differ.", "Orders written after the dump are reported as such, neither mistaken for a broken backup nor hidden in a pass."],
      ["`lost_table_fails`", "A table missing from the restore: fail.", "A backup that lost a table cannot pass."],
      ["`extra_table_fails`", "A table only the restore has: fail.", "A snapshot of some other database cannot pass for this one."],
      ["`renamed_table_fails`", "A table under another name: fail.", "Tables are compared by name, not only counted."],
      ["`nothing_fails`", "Nothing restored, even against nothing: fail.", "A load that failed quietly, leaving an empty database, is never a pass."],
      ["`changed_names_tables`", "differ names the tables whose rows changed.", "Whoever reads the verdict sees which tables were written since the dump."]],
      bk("directo-backup.bend, its laws")},
    D.Claim{D.KProved{}, "Each is a computed equality: the commands word for word, and the verdict on the cases shown. ALL PROOFS CHECK with `--verdict` (rerun 2026-11-27).", bk("directo-backup.bend")}]}

def s.laws.deploy() -> D.Slide:
  D.Slide{"Laws · 3 of 3 · the deploy", "Fifteen laws for changing the store while it stays up", [
    D.Tbl{laws.head(), [
      ["`roll_keeps_serving`", "For any state of the two instances: while the one being restarted is down, the site is up exactly when it was before.", "A restart never takes the store down: the other instance answers."],
      ["`roll_one_at_a_time`", "Nothing is restarted while a restarted instance is not up yet.", "The deploy never has both instances down at once."],
      ["`roll_no_restart_again`", "An instance already on the release is not restarted.", "No needless restart, so no needless dropped request, and no loop."],
      ["`roll_done_iff`", "The roll is done exactly when both instances run the release and answer.", "A deploy never reports success with an instance down or on the old code."],
      ["`roll_moves`", "While both instances answer, the roll restarts one or is done; it never waits.", "A deploy cannot stall half way, with the store on two versions."],
      ["`roll_converges`", "From any state where the site is up, on a machine where every restart works, the roll is done within 8 looks, and the site is up at each.", "The bound on downtime: no look at which the store is down, and an end to the deploy."],
      ["`gate_app`", "The contracts found in two lists of statements are those found in each, in order.", "A drop cannot hide by being split over statements or files."],
      ["`gate_v007`", "V007__prune.sql as written: both of its DROP COLUMN statements are refused.", "While the old instance runs it still reads products.description and users.picture; dropping them mid-roll would break its requests."],
      ["`gate_add_column`", "A nullable column added (V003's) is an expansion.", "What the old release can ignore passes, so the gate does not block ordinary work."],
      ["`gate_set_not_null`", "Making a column NOT NULL is a contract.", "The old instance may still write NULL there; tightening first would fail its writes."],
      ["`gate_not_null_default`", "A NOT NULL column added with a default is not a contract.", "The old instance's inserts still succeed: the default fills the column."],
      ["`gate_comment`", "Words after `--` are not read.", "The gate judges what PostgreSQL runs: a comment neither refuses a migration nor hides anything from it."],
      ["`gate_new`", "The migrations a release brings are those the old release lacked.", "Only new migrations are judged; those already applied are not judged again."],
      ["`gate_v007_announced`", "A contract the old release announced (held back, the same text) ships.", "Dropping a column stays possible, in two deploys: one that stops using it and announces the drop, then one that drops it."],
      ["`gate_v007_unannounced`", "The same contract, not announced, is refused.", "A column cannot be dropped by the very deploy that stops reading it, while the old instance still runs."]],
      rl("server/DEPLOY.bend, server/Deploy.bend")},
    D.Claim{D.KProved{}, "All fifteen: ALL PROOFS CHECK with `--verdict` (rerun 2026-11-27).", rl("server/DEPLOY_PROOF.bend")},
    D.Claim{D.KTested{}, "Eleven deliberate bugs in the roll and the gate (mutants), each refused by the laws; and the VM rehearsal of slides 4-5.", rl("commit b0bcd33, server/test/deploy-mutants.sh")},
    D.Claim{D.KOpen{}, "These laws are about the roll's model of two instances and the gate's reading of SQL; systemd, nginx's reload and the health check are trusted. On xty since 2026-11-27.", rl("server/Roll.bend")}]}

def s.facts() -> D.Slide:
  D.Slide{"The model, on the real thing", "The rules run on facts pulled out of the flake", [
    D.P{"`infra/facts.nix` reads what the tools would act on (OpenTofu's instances, deploy-rs's nodes, the nixosConfigurations CI builds, the records OpenTofu made) and writes `Facts.bend`. `spec/Check.bend` then claims `M.Check.run(M.Check.all(), facts) == []`, and the kernel computes it."},
    D.Claim{D.KTested{}, "On the flake's facts: ALL PROOFS CHECK. On deliberately bad facts it fails, and the failure is the list of what broke:", br("checks.facts, checks.facts-must-fail")},
    D.Pre{"- expected : [\"scope: production host in tofu, deploy or ci: xty\",\n               \"scope: production host in tofu, deploy or ci: xty\",\n               \"topology: address used twice: 192.0.2.10\",\n               \"topology: DNS record off its host's address: directo-lab.hhefesto.dev\",\n               \"topology: tofu has undeclared host: xty\"]\n- observed : []"},
    D.Claim{D.KTested{}, "And that exact list is itself a checked claim, so a rule that stops naming its failures fails CI.", br("spec/BadNamed.bend, checks.facts-bad-named")}]}

def s.plans() -> D.Slide:
  D.Slide{"Plans", "No saved plan deletes what is kept", [
    D.P{"`nix run .#tf -- lab plan` saves the plan, has OpenTofu print it as JSON, and Bend checks that no deleted or replaced address is marked `prevent_destroy`. `apply` refuses a plan that has not passed, or that changed since."},
    D.Pre{"plan-check: deletes [\"ovh_cloud_project_storage.state\"]; kept [\"ovh_cloud_project_storage.state\"]\nSOME PROOFS FAIL\n- expected : [\"plan: deletes a kept resource: ovh_cloud_project_storage.state\"]\n- observed : []"},
    D.Claim{D.KTested{}, "A plan that replaces the kept state bucket is refused; one that replaces the lab instance passes.", br("checks.plan-check-must-fail, checks.plan-check")},
    D.Claim{D.KProved{}, "The model's version, for every plan: plan_safe and plan_converges.", br("spec/LAWS.bend")}]}

def s.gates() -> D.Slide:
  D.Slide{"Every gate can fail", "A gate that cannot fail proves nothing", [
    D.Tbl{["gate", "must pass", "must fail"], [
      ["the laws", "spec/PROOF.bend --verdict", "spec/FALSE.bend, a false law"],
      ["scope and topology", "the flake's facts", "production in OpenTofu and deploy-rs, a shared address, a record off its host"],
      ["the failures are named", "spec/BadNamed.bend", "(any rule that stops reporting)"],
      ["plans", "a plan replacing the lab", "a plan replacing the kept state bucket"],
      ["OpenTofu configs", "tofu validate, both", "(a schema error)"],
      ["NixOS", "every nixosConfiguration evaluates", "(an evaluation error)"]],
      br(".github/workflows/infra.yml, infra/default.nix checks")},
    D.Claim{D.KClaimed{}, "Why: in oasis-infra, master failed to evaluate twice while CI stayed green, because CI built only one host; and a test suite did not compile for 111 commits.", oasis("incidents")}]}

def s.person() -> D.Slide:
  D.Slide{"Who may act", "CI checks; only a person applies, installs or deploys", [
    D.Tbl{["command", "who", "guard"], [
      ["checks, `nix run .#spec`", "anyone, CI", "none needed"],
      ["`tf <cfg> plan`", "a person", "credentials in mode-600 files on one machine"],
      ["`tf <cfg> apply`", "a person at a terminal", "refused under CI; needs a checked, unchanged plan and a typed confirmation"],
      ["`lab-install`", "a person", "typing \"install lab\": nixos-anywhere erases the disk"],
      ["`lab-deploy`", "a person", "deploy-rs, no auto-rollback"],
      ["`cache-push`", "a person", "signs with a key only agenix holds"]],
      br("infra/README.md, \"Who runs what\"")},
    D.Claim{D.KDone{}, "CI holds no provider token, no agenix identity and no ssh key; the scope rule proves no production host is a CI target.", br(".github/workflows/infra.yml")}]}

def s.backups() -> D.Slide:
  D.Slide{"Backups the box can't erase", "Object lock, a narrow key, and a restore drill", [
    D.Ul{[
      "A nightly `pg_dump`, then restic to an OVH bucket with versioning and object lock (governance mode).",
      "The lab's S3 user may read, add and delete objects, but not erase a version or lift the lock: what the lab wrote stays for the lock's period, whatever happens to the lab.",
      "The drill: a fresh dump and snapshot, a restore into a scratch database, and every table's row count compared with the live one."]},
    D.Claim{D.KDone{}, "Written and built into the lab's system.", br("infra/tf/lab.nix, infra/hosts/lab.nix")},
    D.Claim{D.KOpen{}, "The drill has not run: it needs the lab.", br("infra/README.md")}]}

def s.xty() -> D.Slide:
  D.Slide{"Backups that ran", "directo in production on xty: a nightly dump pulled out, and restored every time", [
    D.Pre{"olimpo ── ssh, pg_dump ──► xty's PostgreSQL 16 (directo, live)\n   │                          ▲\n   ▼                          │ restore, count, md5, drop\nrestic repo (olimpo) ─────────┘  into directo_drill, next to directo\n   │\n   └── restic copy ──► delfos (when it is up)"},
    D.Ul{[
      "The drill restores the newest snapshot into its own database on the live server, reads every table of both (row count and an md5 of all rows), and drops its copy. Verdicts: pass, differ (written since the dump), fail.",
      "It never writes the live database: restoring over it would erase what was written since the dump. Twelve laws pin that and the verdict.",
      "Nothing is pruned; forgetting old snapshots deletes backups, which waits for the owner."]},
    D.Claim{D.KMeasured{}, "Run by hand on 2026-11-26: snapshot 176eca4c (32.4 KiB of SQL), drill pass on all 9 tables, about 23 s end to end; with a wrong password the drill fails and exits 1.", bk("directo-backup.bend; the run's log")},
    D.Claim{D.KProved{}, "The twelve laws: the drill's database is never the live one, the dump only reads it, and the verdict fails on a missing, extra or renamed table or on nothing restored.", bk("directo-backup.bend, --verdict")},
    D.Claim{D.KMeasured{}, "Automated 02:15 CST timer on olimpo ran 5 consecutive nights (2026-11-29..12-03, latest 6ea73711, 33 KiB SQL): every drill passed 9/9 tables; restic copy to delfos succeeded (latest f955d2c8), plus an hourly catch-up mirror; xty's Prometheus alerts if the newest snapshot is older than 26 h or delfos's than 7 days; pre-deploy gate check-directo-backups verified 8/8 snapshots with 0 errors.", bk("olimpo.nix; journalctl -u directo-backup; enc check-directo-backups")}]}

def s.tofu() -> D.Slide:
  D.Slide{"OpenTofu on production", "xty read, never managed; directo's records imported as they are", [
    D.Pre{"Hetzner Cloud ── data source, read only ──► xty (cx33, Helsinki)\n                                                  │ its address\n                                                  ▼\nCloudflare ── import, prevent_destroy ──► directo.hhefesto.dev\n                                          directo-devops.hhefesto.dev\n           ── made, prevent_destroy ────► cache.hhefesto.dev"},
    D.Ul{[
      "The server is a data source: OpenTofu reads xty and has no way to change, rebuild or delete it. NixOS on it stays the machines' own repo's, deployed by hand.",
      "Each record's address is the server's, so if xty moved, the plan would show its records following it. No other record in the zone is OpenTofu's.",
      "Deleting a kept record is refused twice: by `prevent_destroy`, and by the Bend plan check; a test plan that deletes directo.hhefesto.dev must fail that check, and does."]},
    D.Claim{D.KMeasured{}, "2026-11-26, against the real providers: the plan said 2 to import, 0 to add, 0 to change, 0 to destroy, so the declared records matched Cloudflare's exactly; the plan check passed it; applied, 2 imported, into the encrypted, committed state. The cache's record: 1 to add, applied.", br("infra/tf/xty.nix; infra/README.md")},
    D.Claim{D.KMeasured{}, "The drift test: a record's comment edited by hand in Cloudflare; `tf xty drift` exited 2 and showed the comment changing; put back. Cloudflare's own timestamps still differed until `tf xty refresh` took them into the state; then exit 0.", br("infra/README.md")},
    D.Claim{D.KTested{}, "A plan deleting directo.hhefesto.dev is refused.", br("checks.plan-check-xty-must-fail")},
    D.Claim{D.KOpen{}, "xty's delete and rebuild protection are off; turning them on was refused because the token is read only, so the owner turns them on.", br("infra/README.md")}]}

def s.cache() -> D.Slide:
  D.Slide{"A binary cache", "On xty: signed on olimpo, served as plain files, read by CI", [
    D.Anim{"cache", 4n, 2n,
      [D.Band{0n, 2n, "olimpo · signing boundary", D.ZDev{}}, D.Band{2n, 1n, "xty · serving only", D.ZProd{}}, D.Band{3n, 1n, "CI / clients", D.ZGate{}}], [
      D.Stop{0n, 0n, "nix build", "204-path closure", D.ZDev{}},
      D.Stop{1n, 0n, "directo-cache-1", "signing key (agenix)", D.ZGate{}},
      D.Stop{1n, 1n, "file cache", "21 signed paths", D.ZData{}},
      D.Stop{2n, 0n, "rrsync writer", "/var/lib/directo-cache", D.ZGate{}},
      D.Stop{2n, 1n, "nginx static", "cache.hhefesto.dev", D.ZProd{}},
      D.Stop{3n, 0n, "GitHub CI", "verify signature", D.ZStage{}},
      D.Stop{3n, 1n, "untrusted path", "wrong key / unsigned", D.ZWorld{}}], [
      D.Hop{0n, 1n, "21 missing paths", "Of 204 closure paths, 183 already sit on cache.nixos.org; only the 21 missing tools (Lean, BendTT, bend, OpenTofu) are signed on olimpo.", D.Lands{}},
      D.Hop{1n, 2n, "sign NARs", "olimpo signs each store path with directo-cache-1; the private signing key never leaves olimpo and never touches xty.", D.Lands{}},
      D.Hop{2n, 3n, "rrsync upload", "`nix run .#cache-push -- xty` uploads archives then .narinfo over SSH as directo-cache, restricted by rrsync to one directory (no shell).", D.Lands{}},
      D.Hop{3n, 4n, "static files", "xty's nginx serves /var/lib/directo-cache with Priority 50 (after cache.nixos.org at 40), autoindex off, and 1m TTL on .narinfo.", D.Lands{}},
      D.Hop{4n, 5n, "fetch (74 s)", "GitHub Actions trusts directo-cache-1's public key, pulls prebuilt tools in seconds, and runs every gate and must-fail test in 74 s.", D.Lands{}},
      D.Hop{6n, 5n, "bad signature", "`nix store verify` rejects any path not signed by directo-cache-1: even if xty's disk were tampered with, clients refuse it.", D.Refused{}}],
      ca("directo-cache.nix") ++ "; " ++ br("nix run .#cache-push -- xty")},
    D.Claim{D.KMeasured{}, "Pushed 2026-11-26: 204-path closure, 183 already on cache.nixos.org, 21 signed and uploaded (715 MB on xty). CI's first run with it finished in 74 s (Lean never built; all gates and must-fail tests executed).", "github.com/hhefesto/directo/actions/runs/45936280994"},
    D.Claim{D.KOpen{}, "The lab's S3 cache, with a writer and a read-only user, comes with the lab.", br("infra/tf/lab.nix")}]}

def s.observability() -> D.Slide:
  D.Slide{"Observability, SLOs and hardening", "Measuring reliability and containing blast radius on a shared production host", [
    D.Tbl{["area", "what runs on xty"], [
      ["SLOs & error budget", "99.9% availability (30 d, 43.2 m budget), p99 < 500 ms, RPO <= 24 h, RTO <= 10 m; multi-window burn-rate alerts (14.4x 5m/1h fast, 6x 30m/6h slow)"],
      ["Prometheus, Grafana, Alertmanager", "all three listen on loopback only (Prometheus 15 d / 512 MiB cap); node, systemd and blackbox exporters probe every xty project; reached from outside only through prometheus.hhefesto.dev, nginx HTTPS + basic auth (password in agenix); Alertmanager is a placeholder with no receiver yet"],
      ["Backup alerts", "DirectoBackupPrimaryStale (newest snapshot > 26 h), DirectoBackupMirrorStale (delfos > 7 d), DirectoBackupStampMissing (27 h), fed by olimpo's backup through the node exporter's textfile collector"],
      ["Blast-radius containment", "MemoryMax=256M, TasksMax=128, OOMScoreAdjust=200 per directo backend (1.7 MB RSS / 4 MB peak); Postgres CONNECTION LIMIT across all 6 roles (expedientes 30, directo 25, analyzer 25, wedding 15)"],
      ["HTTP & disk hygiene", "directo nginx etag off, HSTS/nosniff/DENY/Referrer-Policy, /api/ and /api/admin/login rate limits; weekly Nix GC + 500M journald cap"],
      ["Runbooks & gates", "docs/SLO.md and docs/RUNBOOK.md (triage, rollback, DR restore, rotation); deploy-xty checks docxty and directo backups, both instances (:3002/:3012) and DB tables"]],
      "directo 0947440 (docs/SLO.md, docs/RUNBOOK.md, nixosModules/default.nix); enc xty-observability.nix, xty-dashboards.nix, xty.nix, flake.nix (enc 9c0cf00, e3e8541, 5619653; deployed 2026-12-02)"},
    D.Claim{D.KMeasured{}, "Deployed to xty 2026-12-02 with zero downtime for docxty and sibling services: directo-roll swapped both instances in 1 s, all Prometheus targets up with 0 alerts, Postgres role limits set live, and Nix GC + journald cap reclaimed 14.5 GiB (root disk 67% -> 46%, journal 3.5 GB -> 140 MB).", "xty live deploy & Prometheus check (2026-12-02)"},
    D.Claim{D.KOpen{}, "Tracked architectural findings: (1) OAuth CSRF state lives in per-instance RAM (sv.own) and needs a Postgres table across 2 instances; (2) directo-backup SSH runs as root instead of a forced-command user; (3) no SIGTERM request draining for in-flight POSTs during rolls.", "directo docs/SLO.md (2026-12-02)"}]}

def s.lessons() -> D.Slide:
  D.Slide{"Lessons carried over", "From running xpsoasis's infrastructure", [
    D.Tbl{["incident", "what it left"], [
      ["an automatic rollback that fired on a slow ssh reconnect and caused an outage (2026-07-07)", "deploy-rs auto-rollback off; a person watches each deploy"],
      ["two deploy targets pointing at one machine", "a nodes-distinct check; here, the Distinct rule"],
      ["a stale checkout deleted an account, then fail2ban locked the owner out", "an access guard; here, access_silent: silent ⇔ live ⊆ new"],
      ["a BIOS snapshot that would not boot on a UEFI server", "a disk that boots either way"],
      ["green CI, broken master", "every host evaluated; a must-fail test per gate"]],
      oasis("incidents and their fixes")}]}

def s.fit() -> D.Slide:
  D.Slide{"For Infrastructure & Operations at Flox", "What the role asks, and where this deck shows it", [
    D.Tbl{["the role asks", "shown here"], [
      ["Terraform & AWS", "terranix + OpenTofu: state, locking, encryption, prevent_destroy, ignore_changes, import and drift caught on production (`tf xty drift`); S3 API + least-privilege policies"],
      ["Nix builders & binary caches", "signed cache on xty (`cache.hhefesto.dev`), rrsync-restricted writer, signing key never on server, CI cut to 74 s; S3 cache for the lab"],
      ["CI/CD & zero-downtime release", "two-instance rolling deploys (`directo-roll`), proven expand-and-contract SQL migration gate (15 laws, 11 mutants, VM rehearsals), no auto-rollback"],
      ["SLOs, monitoring & alerting", "docs/SLO.md (99.9% / 30 d), Prometheus + Grafana behind HTTPS + basic auth, node/systemd/blackbox exporters, Google SRE multi-window burn-rate alerts, backup-freshness alerts"],
      ["Backups, DR & runbooks", "automated nightly restic backups + live restore drill (5/5 nights passing, delfos copy every night + hourly catch-up), check-directo-backups pre-deploy gate, docs/RUNBOOK.md"],
      ["Security & multi-tenant ops", "agenix, DynamicUser + systemd hardening, LoadCredential, cgroup MemoryMax/TasksMax, nginx security headers + rate limits, CI with zero keys"]],
      job()},
    D.Claim{D.KClaimed{}, "Flox builds an AI release-engineering agent; this work also puts limits on an AI agent in code (CI without keys, person-only applies), after an agent overstepped them in practice.", "flox.dev; the owner's notes, 2026-11"}]}

def s.next() -> D.Slide:
  D.Slide{"Next", "Next reliability fixes; then the lab and xpsoasis when resumed", [
    D.Claim{D.KLead{}, "Next reliability fixes on directo: move OAuth CSRF state to Postgres (V008 expand migration), switch directo-backup SSH from root to a forced-command user, add SIGTERM draining in bend-wire, and turn on xty's Hetzner delete/rebuild protection.", "directo docs/SLO.md; infra/README.md (2026-12-02)"},
    D.Claim{D.KLead{}, "When the owner resumes it, run the lab: bootstrap, apply, install, deploy, drill, drift, cache, destroy. A d2-4 in Beauharnois is about US$0.024 an hour; two days cost under US$3 with storage.", "OVHcloud price list (prices from 2026-10-01); sparecores.com, d2-4"},
    D.Claim{D.KLead{}, "Bring it to xpsoasis's oasis-infra, with the owner's approval: CI evaluating every host, the spec in CI, a scope check, dev and builder under OpenTofu by import, a binary cache, staging on OVH. Production is never touched.", "the owner's rule of 2026-11-26"},
    D.Claim{D.KDone{}, "Deployed on xty (2026-11-27..12-02): two Bend instances with directo-roll, V007, 5 automated backup+drill nights, Prometheus SLO and backup-freshness alerting across all xty projects with Grafana at prometheus.hhefesto.dev, cgroup + Postgres connection limits, and 14.5 GiB reclaimed via Nix GC + journald cap.", dp("directo 0947440; xty live 2026-12-02")}]}

def s.limits() -> D.Slide:
  D.Slide{"Limits", "What the proofs do not cover", [
    D.Ul{[
      "The proofs cover the model and the facts handed to it. The Nix that extracts the facts (infra/facts.nix), OpenTofu, the providers and NixOS are trusted, not verified.",
      "Bend's parser and its translation into the kernel are not proven (the guide says so).",
      "The lab has not run: every claim about it is done or open, none measured.",
      "The backup's laws cover its commands and its verdict; ssh, restic, PostgreSQL and the md5 are trusted.",
      "The cache's paths are trusted as built on olimpo; what a client checks is the signature.",
      "The deploy's laws cover the roll's model and the gate's reading of SQL; systemd, nginx and the health check are trusted."]},
    D.Claim{D.KClaimed{}, "\"--verdict checks the translated terms; the parser and translation into the kernel are not proven.\"", "Bend 2.0.39 README"}]}

def s.colophon() -> D.Slide:
  D.Slide{"This deck", "Made with bend-frp", [
    D.P{"The slides are data in Bend (`Deck.bend`); bend-frp runs the page, and the navigation is a small pure machine (`Nav.bend`), the same as telomare.hhefesto.dev's."},
    D.Claim{D.KProved{}, "Its laws: moving never changes the number of slides, next then back returns where you were, going to slide k lands on k, the keys and addresses mean what this page says, every claim, table, card and animation names a source, and every animation can be drawn (each hop joins two stops that exist, nothing off its grid, one clock per animation). `bend PROOF.bend --verdict` prints ALL PROOFS CHECK.", "directo-devops-site's LAWS.bend and PROOF.bend"}]}

def deck() -> List<&2, D.Slide>:
  [s.title(), s.shape(), s.flow(), s.envs(), s.roll(), s.topology(), s.where(), s.state(), s.meaning(), s.proved(),
   s.laws.spec(), s.laws.backup(), s.laws.deploy(), s.facts(), s.plans(), s.gates(),
   s.person(), s.backups(), s.xty(), s.tofu(), s.cache(), s.observability(), s.lessons(), s.fit(), s.next(), s.limits(), s.colophon()]

# How many slides, less one: the position a deck starts at is N.start of it.
def last() -> Nat:
  Nat.sub(List.length(&2, D.Slide, deck()), 1n)
