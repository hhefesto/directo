# directo-devops-site

https://directo-devops.hhefesto.dev (served by xty, a vhost in ~/src/enc): a deck on directo's
infrastructure for Flox's Infrastructure & Operations team. Three machines (xty in production,
olimpo, delfos) declared once in infra/topology.nix, OpenTofu through terranix
on xty's records, secrets in agenix, and a spec in Bend whose laws are proven
and rechecked by the BendTT kernel. A [bend-frp](https://github.com/hhefesto/bend-frp)
page, built the same way as telomare-site (its Doc, Nav, Render, Claims,
laws and proofs are telomare-site's; the slides are new).

Five slides are animations (3, the data flow and verified backups; 4,
dev, staging and prod; 5, zero-downtime rolling deploys; 6, the topology
with more servers (dev, CI/build, staging, release/ops, prod), a proposal;
21, the signed Nix binary cache): `Doc.bend`'s `Anim` block, a grid of stops and the
hops it plays in turn, drawn as an SVG whose SMIL moves a glowing,
eased packet along each animated wire with step progress and source/target
highlights. Under each, controls: restart, step back, play or pause, and
step forward (each step plays, then holds); Bend draws them, and a thin
script in `web/index.html` pauses and moves the SVG's clock (and begins
each turn again: a SMIL clock that begins at its own end runs only once
in Chrome). Each is checked by the
law `drawn` (every hop joins two stops that exist, nothing off its grid,
one clock per animation), and its steps are also written out under it.
Slides 11 to 13 go through the laws one by one (the spec's eighteen, the
backup's twelve, the deploy's fifteen): what each says, and how it
protects the store. Each row opens to show the law's code, word for word,
with every definition and type it uses: `LawCode.bend`, generated from
directo's sources by `./lawcode.sh > LawCode.bend` (the flake's
`checks.lawcode` fails while it is out of date).

Keys: → or space for the next slide, ← back, Home and End, `a` (or Escape)
for every slide on one page; `#N` in the address is slide N, `#all` the
whole deck. Without a script the page is the whole deck as HTML.

## Parts

- `Deck.bend`: the slides, as data. Each claim, table and card carries its
  kind (measured, claimed, tested, proved, done, decided, lead, open) and
  its source; the work itself is directo's branch `plan-terranix`
  (infra/README.md there).
- `Doc.bend`, `Nav.bend`, `Render.bend`, `Claims.bend`, `web/`: as in
  telomare-site.
- `LAWS.bend`, `PROOF.bend`, `proof/`: the navigation's laws, and that
  every claim names a source.

`nix flake check` runs the proofs (`--verdict`), checks every module and
builds the site; `nix build .#claims` lists every claim with its kind and
source.

## Still to do

- An off-site, append-only copy of the backups; then rerun slide 18.
