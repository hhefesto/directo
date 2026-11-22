# directo in Bend (branch `bend`)

The goal: directo, the Querétaro store, written in Bend the way mugen-app was
(`~/src/mugen-app/PORT.md`): the backend a Bend HTTP server on bend-wire and
bend-route, its pages on bend-frp (`~/src/bend-frp`), the shared types Bend
data with JSON through bend-json, and the NixOS module pointing at the Bend
binaries. The Haskell halves stay buildable beside them, to compare against.

The branch starts from `wip-2026-11-22` (cc738c4), master's uncommitted
working tree of 2026-11-22 captured as a commit (the newest code: the Stripe
checkout, V007__prune.sql, Util.hs).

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
| `app/Migrate.hs` (postgresql-simple-migration) | `directo-migrate`, the same binary called by that name: the same `schema_migrations` table and checksums (MD5, base 64), scripts run in one transaction |
| `frontend/client` (Reflex-DOM storefront, 765 lines) | `web/client/`: a bend-frp app (state, a fold of the inputs; the view a function of the state), the same views, hash routes and cart in localStorage |
| `frontend/admin` (Reflex-DOM admin, 480 lines) | `web/admin/`: a bend-frp app, the same five tabs |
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
   `server/PROOF.bend`, `--verdict` too; `server/test/mutants.sh`: 7
   mutants killed).
4. The pages: the storefront and the admin on bend-frp.
5. The flake and the NixOS module.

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

- `psql` (PostgreSQL's client), for every query.
- `curl`, for HTTPS to Stripe, Mercado Pago and Google.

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
