# Held migrations

A migration here is not run: it ships in the bundle's `share/directo/held/`,
not in `share/directo/migrations/`. Holding a contract (a migration that drops
or tightens what older code reads) announces it: this release reads nothing
it drops, and the next release may run it.

directo-roll's gate (server/Deploy.bend, `Gate.judge`) lets a contract new to
a release through only when the release running holds the same text here.
So a contract takes two deploys: hold it (this release stops reading what it
drops), then move it to `backend/migrations/` in a later release.

- `V007__prune.sql` drops `products.description` and `users.picture`. The
  owner, 2026-11-27: "Hold it back to a later deploy, after the Bend backend
  has run". The Haskell backend running in production reads both columns and
  holds nothing, so moving V007 into the first Bend deploy would be refused
  (the law `gate_v007`); from the release after it, which runs on a database
  where the Bend backend (holding V007) is what serves, it can ship. The
  rehearsal (flake check `rehearsal`, release v3) does just that, under
  traffic.
