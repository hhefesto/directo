# Held migrations

A migration here is not run: it ships in the bundle's `share/directo/held/`,
not in `share/directo/migrations/`. Holding a contract (a migration that drops
or tightens what older code reads) announces it: this release reads nothing
it drops, and the next release may run it.

directo-roll's gate (server/Deploy.bend, `Gate.judge`) lets a contract new to
a release through only when the release running holds the same text here.
So a contract takes two deploys: hold it (this release stops reading what it
drops), then move it to `backend/migrations/` in a later release.

Nothing is held now.

- `V007__prune.sql` drops `products.description` and `users.picture`. The
  owner, 2026-11-27: "Hold it back to a later deploy, after the Bend backend
  has run". It was held here in the first Bend release (8f64171, deployed to
  xty 2026-11-27 14:14), which reads neither column; it moved to
  `backend/migrations/` in the release after it (the owner, 2026-11-27: "for
  directo: you can commit, merge, push, deploy with migration"). The flake's
  `backendBundleFirst` rebuilds that first release (V007 held), so the
  rehearsals still deploy Haskell -> first Bend release -> this one
  (`rehearsal-prod`'s `prune` step runs V007 under traffic).
