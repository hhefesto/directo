# directo's backend in Bend

The Haskell backend (`backend/`: servant, warp, postgresql-simple, aeson,
http-client-tls) in Bend, designed as Conal Elliott designs: first what each
part means, then the machine that does it, and laws (or, where Bend cannot
prove, checks against the Haskell backend) saying the machine does what the
meaning says.

## What it means

**The backend** means a function from requests to responses: each response
is a function of the request, the database's state when it arrives, the
clock (an order's day, a session's age) and fresh randomness (session
tokens, sign-in states). What the backend keeps of its own, beside the
database, is the set of pending Google sign-in states (OAuth.hs's MVar'd
map): one computation, the keeper (`Main.bend`'s `sv.own`), holds it and
runs the jobs sent to it one at a time, so it means the requests' changes
folded in the order the keeper took them.

**The API** (`Api.bend`) is a value of bend-route's description type,
Api.hs's routes in servant's order; a request means, to it, a hit (what its
handler is given), a miss (404, 405, 415) or a bad request (400), and the
handlers (`Main.bend`) are a server of its type, computed from it.

**A request's body** means what aeson makes of it (`Aeson.bend`,
`Req.bend`): a value of the route's type, or aeson's words for why not, as
servant answers them (400). Numbers servant and aeson read as Haskell Ints
(64 bits) are kept as their digits (`shared/Int.bend`), since a Bend Nat past
2^48-1 stops the program: one request must not be able to stop the backend.

**An id in a path** means an Int64 read as http-api-data reads it; servant
reads a route's captures before anything else of it, and an id that does
not read is answered 400 whatever else the request says, so the backend
reads the ids first (`ap.ids`: the pieces of the path that fall on an id,
on every way through the API the path fits).

**An order's states** are a relation, legalTransitions (`db.legal`), and a
move is a compare-and-swap on the stored state (Db.hs's `transition`): it
happens only if the order is still where it was read, and entering Paid
takes the order's stock (floored at zero, each shortfall an event).

**Placing an order** means: the cart checked against the products (empty:
refused; item by item, the first unknown or short says why), then the
reference, the order (its total summed as Haskell's Int sums, modulo 2^64),
its items and its first event, in one transaction, each step where
createOrder takes it, so that a cart the database refuses leaves the
sequences as the Haskell backend leaves them.

**directo-migrate** (`Migrate.bend`) means what Migrate.hs's run of
postgresql-simple-migration does: the scripts of MIGRATIONS_DIR (but
dotfiles), sorted by name, each in turn Ok (its row in
`schema_migrations` has its checksum: the base 64 of its MD5,
`Md5.bend`), run (no row: its text runs, then its row is written) or
refused (its row has another checksum: the run stops there, "migration
error: NAME", and what ran before it is kept, as withTransaction commits
it); a script that fails rolls all of the run back. The machine: psql
twice, a read (rolled back) and the writes in one transaction, which first
checks, under a lock, that the rows are still what the read saw; each
script given to psql as an argument, which psql sends to the server as it
is (it reads no backslash commands or variables in it), as
postgresql-simple's execute_ sends it. A script that cannot be such an
argument (not UTF-8, a NUL byte, past 128 KiB) is refused before anything
runs.

## Laws

`PROPOSED.bend` states them (for the human to move into a `LAWS.bend`, or
reword); `PROOF.bend` proves them; `bend PROOF.bend --verdict` (Lean 4.34.0
in PATH) prints ALL PROOFS CHECK:

- what the database and the JSON hold reads back: a state stored as its
  text, and sent as its name, reads back as that state (`st_db`,
  `st_json`); a category, by its name and by its label (`cat_db`,
  `cat_json`, `cat_label`);
- every legal move goes forward on an order's way (`legal_forward`, with
  `db.rank`): an order never returns to a state it left and is paid (its
  stock taken) at most once; nothing leaves Completed or Cancelled
  (`legal_completed`, `legal_cancelled`);
- the guía's declared weight is additive over its lines (`grams_append`);
- an empty cart is refused, whatever the products (`cart_empty`).

`test/mutants.sh` breaks the code on purpose, one mistake at a time, and
checks that `--verdict` fails: a move back (Shipped to Paid), Cancelled
ranked low, a gram too many per line, an empty cart taken, two states
stored as one text, a label that is another category's name, a name that is
another's: each is killed. A state's or a label's text renamed consistently
still reads back, so the laws allow it; `compare.sh`'s tables catch it.

## Where it stands

| Part | Machine | Checked |
|---|---|---|
| HTTP/1.1, the API (`bend-wire`, `bend-route`, `Api.bend`) | Api.hs's 31 routes under `/api` | compare.sh |
| Bodies (`Aeson.bend`, `Req.bend`) | aeson's tokenizer and generic FromJSON: its words for every refusal | compare.sh (bodies that do not read, numbers at their edges); `probe/Req.bend` (15 ok) |
| Int64 (`shared/Int.bend`) | sign and digits; read as servant reads a capture | `shared/probe/Int.bend` (28 ok) |
| The database (`Pg.bend`, `Db.bend`) | every query of Db.hs as a psql script, one transaction where Db.hs has one | compare.sh: every table and sequence the same |
| Sessions, bcrypt (`Auth.bend`) | bend-bcrypt, run as `directo-backend bcrypt-check` (a process of its own) | compare.sh (sign-in), `probe/Bcrypt.bend` |
| Util (`Util.bend`) | HMAC-SHA-256 (bend-sha2), `k=v` lists, URL encoding | `probe/Util.bend` (5 ok: RFC 4231 cases 1, 2, 6) |
| Payments, webhooks (`Pay.bend`, `Http.bend`) | Mercado Pago and Stripe through curl; their signatures checked in Bend | compare.sh: the webhooks' signatures (Stripe's, Mercado Pago's), their events applied; the providers' own APIs are not called (they would be the real ones) |
| Google sign-in (`OAuth.bend`) | the code flow through curl; the states in the keeper | compare.sh: the login redirect, refused callbacks; a live code exchange is not made |
| The connection (`Conn.bend`) | DATABASE_URL's password off psql's command line, into PGPASSFILE | `probe/Conn.bend` |
| directo-migrate (`Migrate.bend`, `Md5.bend`) | Migrate.hs's run, through psql; the directory read by bend-files' `fs.ls.raw` | `test/migrate.sh` (14 cases, 14 same or ok); `probe/Md5.bend` (17 ok: RFC 1321's test suite, padding's edges) |

`test/migrate.sh` runs both directo-migrates on a throwaway PostgreSQL, on
the same cases: **14 cases, 14 same (or ok)** (2026-11-22; on PostgreSQL
16 and 18): the same stdout, exit, schema, rows and `schema_migrations`
(names, checksums, and which rows share a run's time) for a new database,
again, each reading the other's database, a new script, a dotfile, a
changed script, a failing script, an empty and a missing directory, the
settings missing; then the Bend one's own: a password goes to PGPASSFILE
(0600), and a row written by another between its read and its writes
stops the run, rolled back. What differs: the words of an SQL error (the
Haskell one shows libpq's exception, this one psql's message) and of a
directory that does not list.

`test/compare.sh` runs both backends on a throwaway PostgreSQL (its own
data directory in a temp dir, 127.0.0.1 only) with the real migrations, on
the same 318 requests: **318 same, 0 differ; every table and every
sequence the same** (2026-11-22). A request is the same when its status,
media type, Location, Set-Cookie and body are, after the times rows were
made and fresh UUIDs are masked (and the times' format is compared
unmasked on rows given the same times).

What differs, and why:

- The headers compare.sh does not look at: warp sends `Date`, `Server` and
  a chunked body; the Bend server a `Content-Length`.
- The address it listens on: `DIRECTO_HOST` (127.0.0.1 by default; warp
  binds every address). The module's nginx proxies 127.0.0.1.
- A JSON number whose exponent has ten digits or more: aeson reads the
  exponent into an Int (it wraps); here it is taken as 10^9. Whether the
  number is read (whole? within 64 bits?) is the same; the number quoted in
  the refusal is not.

## Outside Bend

- `psql`, for every query and for the migrations (PORT.md: what a
  pure-Bend PostgreSQL client needs).
- `curl`, for HTTPS to Mercado Pago, Stripe and Google (PORT.md: TLS).
- `chmod`, for PGPASSFILE's mode.

## Running

    bend Main.bend -o directo-backend               # clang in PATH
    bend Migrate.bend -o directo-migrate
    test/compare.sh ./directo-backend [HS_BUNDLE]    # against the Haskell one
    test/migrate.sh ./directo-migrate [HS_BUNDLE]    # psql, pg_dump, initdb in PATH
    PATH=<lean4-4.34.0>/bin:$PATH bend PROOF.bend --verdict
    test/mutants.sh                                  # bend and lean in PATH

HS_BUNDLE defaults to `.#directo-backend-bundle-haskell`. The flake builds
both programs as `.#directo-backend-bundle` (psql, curl and chmod put in
their PATH), and `nix flake check` runs compare.sh, migrate.sh,
mutants.sh, the probes and `--verdict` in its sandbox (PORT.md: the
numbers).

`bend FILE --check-only` on a module that runs programs prints SOME PROOFS
FAIL for its foreign effects (Process.run, files, sockets): what is
checked there is that nothing else fails.
