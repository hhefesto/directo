# directo in Bend (branch `bend`)

The goal: directo, the Querétaro store, written in Bend the way mugen-app was
(`~/src/mugen-app/PORT.md`): the backend a Bend HTTP server on bend-wire and
bend-route, its pages on bend-frp (`~/src/bend-frp`), the shared types Bend
data with JSON through bend-json, and the NixOS module pointing at the Bend
binaries. The Haskell halves stay buildable beside them, to compare against.

The branch starts from `wip-2026-11-22` (cc738c4), master's uncommitted
working tree of 2026-11-22 captured as a commit (the newest code: the Stripe
checkout, V007__prune.sql, Util.hs).

Where it stands (2026-11-22): every step below is done. The flake builds
the Bend halves by default and the NixOS module runs them; `nix flake
check` builds them and runs the checks against the Haskell halves (it
passed: the numbers are below). Nothing is deployed, and the branch is not
merged or pushed.

| Flake output | What it is |
|---|---|
| `directo-backend-bundle` | the Bend backend (`bin/directo-backend`) and the Bend `bin/directo-migrate`, with `share/directo/migrations`; the module's default |
| `website` (also `default`) | the bend-frp pages (`directo-pages`: the storefront at `/`, the admin at `/admin/`) and `frontend/static`; the module's default |
| `directo-backend-bundle-haskell` | the Servant backend and the Haskell directo-migrate, the same layout: to compare against |
| `website-reflex` | the Reflex-DOM pages: to compare against |
| `bend` | the pinned Bend (2.0.39, bend-frp's) |

## What changes, part by part

| Now (Haskell) | In Bend |
|---|---|
| `shared/` `Directo.Types`: the wire types, aeson's generic JSON, the labels, `store`, `centsToMxn` | `shared/Types.bend`: the same types as Bend data, their JSON as bend-json shapes (aeson's generic encoding: fields by name, nullary constructors as their names), the same labels and formatting |
| `backend/` Servant + warp (`Api.hs`, 13 store routes and 18 admin routes under `/api`) | `server/`: an HTTP/1.1 server on `TCP.listen` (bend-wire's Serve), the API a bend-route value, a handler per route, on the port and path nginx proxies (`DIRECTO_PORT`, `/api/`) |
| `Db.hs` (postgresql-simple, one connection behind an MVar) | `server/Db.bend`: each query and each transaction a SQL script run by `psql` through `Process.run` (parameters as psql variables, quoted by psql; rows back as JSON, read with bend-json); what a pure-Bend PostgreSQL client would need is written down below |
| `OrderRef.hs` | the same reference, `DIR-YYYYMMDD-NNNN`, from the same sequence |
| `Auth.hs` (bcrypt, UUID tokens, cookies) | `server/Auth.bend`: bcrypt checked by bend-bcrypt (in a process of its own, as mugen-app does, so a check does not hold the event loop), UUID v4 tokens from bend-entropy, the cookies as Auth.hs writes and reads them |
| `Util.hs` (loose JSON fields, `k=v` lists, HMAC-SHA256, constant-time compare) | `server/Util.bend`: the same, HMAC on bend-sha2, hex on bend-radix |
| `MercadoPago.hs`, `Stripe.hs`, `OAuth.hs` (http-client-tls) | the requests built in Bend, sent by `curl` through `Process.run` (the secret and the body on curl's stdin, as a config, never on its command line); the signatures checked in Bend |
| `OAuth.hs`'s pending states (an MVar'd Map) | kept by one computation, its keeper, which runs the jobs sent to it one at a time (as mugen-app's `sv.own`) |
| `app/Migrate.hs` (postgresql-simple-migration) | `server/Migrate.bend`: `directo-migrate`, the same binary called by that name: the same `schema_migrations` table and checksums (MD5 in `server/Md5.bend`, base 64), the same steps and words; the writes in one transaction |
| `frontend/client` (Reflex-DOM storefront, 765 lines) | `web/Client*.bend` (`client.html`): a bend-frp app (state, a fold of the inputs; the view a function of the state), the same views, hash routes and cart in localStorage |
| `frontend/admin` (Reflex-DOM admin, 480 lines) | `web/Admin*.bend` (`admin.html`): a bend-frp app, the same five tabs |
| `frontend/common/Common.hs` (XHR, localStorage, print, clipboard) | bend-frp's effects (`Http`, `StoreGet`/`StoreSet`, `Host` for print and the clipboard) |
| `nixosModules/default.nix` | the same services (`directo-migrate`, `directo-backend`, nginx), pointing at the Bend bundle by default; the Haskell bundle stays a package |

## Order, and where it stands

1. The shared types and their JSON. **Done** (`shared/Types.bend`; the
   Haskell Ints a request may carry as `shared/Int.bend`'s digits).
2. The backend, route by route, against the Haskell one on the same requests
   (`server/test/compare.sh`, on a throwaway PostgreSQL made in a temp dir with
   the real migrations). **Done**: every route served; 318 requests, 0
   differ, every table and sequence the same (`server/README.md` says what
   is compared and what is not: the providers' own APIs are not called).
   Request bodies are read as aeson reads them, with its words for a body
   that does not read (`server/Aeson.bend`, `server/Req.bend`).
3. The laws of the pure parts. **Done** (`server/PROPOSED.bend`, proved in
   `server/PROOF.bend`: `bend PROOF.bend --verdict` prints ALL PROOFS CHECK;
   `server/test/mutants.sh`: 7 mutants killed, the 2 changes the laws
   allow allowed).
4. The pages: the storefront and the admin on bend-frp. **Done**
   (`web/README.md`): `web/test/pages.sh` opens each page beside the
   Reflex one in headless Chrome, does the same clicks and typing in both
   and compares what they show: **63 cases, 63 same, 0 differ** (40 of the
   storefront, 23 of the admin), on a database migrated by the Bend
   directo-migrate and served by the Bend backend of
   `.#directo-backend-bundle`.
5. The flake and the NixOS module. **Done**:
   - `directo-migrate` in Bend (`server/Migrate.bend`, MD5 in
     `server/Md5.bend`): `server/test/migrate.sh` runs it and the Haskell
     one on the same cases on a throwaway PostgreSQL: **14 cases, 14 same
     (or ok)**: the same stdout, exit, schema, rows and schema_migrations
     names, checksums and times (rows of one run share one time) on a new
     database, again, each reading the other's database, a new script, a
     dotfile, a changed script (refused the same way, what ran before it
     kept), a failing script (all rolled back), an empty and a missing
     directory, the settings missing; and its own two (a password to
     PGPASSFILE; a row written between its read and its writes: refused).
     The same on PostgreSQL 16 (the module's default server) and 18.
     `server/probe/Md5.bend`: RFC 1321's test suite and padding's edges,
     17 ok.
   - The flake (above), the bend-* libraries as inputs (the revisions
     mugen-app has, the same as `~/src`'s checkouts).
   - The NixOS module (`nixosModules/default.nix`): the same services,
     pointing at `directo-backend-bundle` and `website`; the Bend programs
     are told the server's psql (`DIRECTO_PSQL`) and a `PGPASSFILE` in the
     unit's own runtime directory (0700), so a password in DATABASE_URL
     never reaches psql's command line. The Haskell bundle runs under it
     unchanged (it ignores both).
   - `nix flake check` (2026-11-22, passed): `website`, `backend-bundle`,
     `website-reflex`, `backend-bundle-haskell`; `probes` (65 ok: MD5,
     Util, Req, Int); `proofs` (`--verdict`: ALL PROOFS CHECK);
     `mutants` (9 as wanted, 0 not); `migrate` (14 of 14); `compare` (318
     requests, 318 same, every table and sequence the same); `module` (the
     module evaluated in development and production mode: its services run
     the Bend bundle, nginx serves the Bend pages).

   Not done here: the module run on a machine (no `nixos-rebuild`, no VM:
   olimpo has no KVM); a live payment or Google sign-in (they would call
   the real providers).

## Before production takes it

enc's xty takes `nixosModules.default` with its package defaults, so once
this branch is master and enc's lock takes it, a deploy runs the Bend
backend, the Bend directo-migrate and the Bend pages there. Worth knowing
first:

- The production DATABASE_URL (in the agenix env file, not read here)
  must be a URL (`postgres://user:password@host/db`) for its password to
  go to PGPASSFILE; a conninfo string (`host=... password=...`) is given
  to psql as it is, on its command line (`server/Conn.bend`), where any
  user of the machine can read it. Decided 2026-11-23: production uses the
  URL form. The secret itself was not decrypted to check it; if it holds
  a conninfo string, rewrite it as a URL before this branch is deployed.
- The database there was migrated by the Haskell directo-migrate; the
  Bend one reads its rows as its own (`migrate.sh`: each reads the
  other's database, every script Ok).
- Going back is setting `services.directo.profile.packages` to
  `directo-backend-bundle-haskell` and `website-reflex`.

## Found on the way

- bend-route's `rt.TInt` and `rt.TNat` captures read their digits into a
  Nat, and a Nat past 2^48-1 stops a Bend program ("a Nat past the largest
  immediate"): a path like `/api/tool/99999999999999999999` would stop a
  backend built on them (mugen-app's `tool/:i` is a TInt capture; seen
  here in a probe of `rt.int.read`, not run against mugen-app). bend-json's
  `C.js.SNat` reads a number into a Nat the same way. Here ids are text
  captures read by `shared/Int.bend`, and bodies are read by
  `server/Aeson.bend`; bend-route and bend-json are unchanged (read-only
  from here).
- bend-route writes a capture that does not read as "Error parsing capture
  NAME failed: ..."; servant's body is http-api-data's words alone.

## Outside Bend

What Base has no call for is a program run through `Process.run`, as
mugen-app first ran cmark-gfm:

- `psql` (PostgreSQL's client), for every query, and for the migrations.
- `curl`, for HTTPS to Stripe, Mercado Pago and Google.
- `chmod`, for PGPASSFILE's mode.

The bundle puts the three in the programs' PATH (a binary wrapper:
`makeBinaryWrapper`, no shell); the module points DIRECTO_PSQL at the
server's own psql.

What Base lacks that a C effect file gives (as bend-wire carries its one):
a directory's names, for directo-migrate (bend-files' `Stat.bend`,
`effs/files.c`); the peer's address (bend-wire).

### What a pure-Bend PostgreSQL client would need

- The frontend/backend protocol (version 3) over `TCP.connect`: the startup
  message, then the extended query protocol (Parse, Bind, Execute, Sync) with
  text-format parameters, and reading RowDescription, DataRow,
  CommandComplete, ErrorResponse and ReadyForQuery.
- Authentication: SCRAM-SHA-256 (HMAC-SHA-256 and PBKDF2 on bend-sha2, a
  nonce from bend-entropy, base 64 from bend-radix) and MD5 (an MD5 in Bend);
  trust needs nothing.
- One connection kept by a keeper computation, the jobs (a query, or a
  transaction: several queries with Bend between them) sent to it one at a
  time, as Db.hs's MVar'd connection is used.
- Not reachable from Base: a Unix socket (`TCP.connect` only), so a
  connection over 127.0.0.1, as the module's DATABASE_URL already says.

### What pure-Bend HTTPS would need

TLS 1.3 in Bend (X25519 or P-256, AES-GCM or ChaCha20-Poly1305, SHA-256,
certificate chain validation against the system's roots): a large, careful
piece of work; until then curl.
