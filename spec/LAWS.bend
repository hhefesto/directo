# The claims about directo's infrastructure (spec/Model.bend): what its
# meanings promise.  A person owns this file; PROOF.bend proves it, and a law
# that turns out false is reported, not reworded.

import Base
import ./Model.bend as M

# Pre-deploy checks: a check means the list of its failures, and building
# checks is a monoid homomorphism onto lists (Both is ++, Pass is [])
# -----------------------------------------------------------------------

law check_pass:
  for +f: M.Facts
  {M.Check.run(M.Pass{}, f) == [] : List<&2, String>}

law check_both:
  for -a: M.Check
  for -b: M.Check
  for +f: M.Facts
  {M.Check.run(M.Both{a, b}, f) == M.Nm.app(M.Check.run(a, f), M.Check.run(b, f)) : List<&2, String>}

law check_assoc:
  for a: M.Check
  for -b: M.Check
  for -c: M.Check
  for +f: M.Facts
  {M.Check.run(M.Both{M.Both{a, b}, c}, f) == M.Check.run(M.Both{a, M.Both{b, c}}, f) : List<&2, String>}

law check_unit:
  for a: M.Check
  for +f: M.Facts
  {M.Check.run(M.Both{a, M.Pass{}}, f) == M.Check.run(a, f) : List<&2, String>}

# a deploy passes both checks iff it passes each
law passes_both:
  for a: M.Check
  for -b: M.Check
  for +f: M.Facts
  {M.Check.passes(M.Both{a, b}, f) == Bool.and(M.Check.passes(a, f), M.Check.passes(b, f)) : Bool}

# Scope: the scope rule is silent iff nothing tofu, deploy-rs or CI acts on
# is a production host
# ---------------------------------------------------------------------

law scope_meaning:
  for +f: M.Facts
  {M.Nm.is_nil(M.Rule.run(M.Scope{}, f)) == M.Nm.disjoint(M.Facts.acted(f), M.Host.prods(M.Facts.hosts(f))) : Bool}

# and that union splits: each tool on its own stays off production
law scope_split:
  for +tf: List<&2, String>
  for +dp: List<&2, String>
  for -ci: List<&2, String>
  for +p: List<&2, String>
  {M.Nm.disjoint(M.Nm.app(M.Nm.app(tf, dp), ci), p) == Bool.and(Bool.and(M.Nm.disjoint(tf, p), M.Nm.disjoint(dp, p)), M.Nm.disjoint(ci, p)) : Bool}

# Promotion: nothing reaches production, and a move happens iff it is the
# dev -> stage edge and the commit ran on dev
# ---------------------------------------------------------------------

law never_prod:
  for +h: List<&2, M.Run>
  for +from: M.Env
  for +c: String
  {M.Prom.promote(h, from, M.Prod{}, c) == None{} : Maybe<&2, List<&2, M.Run>>}

law promote_iff:
  for +h: List<&2, M.Run>
  for +from: M.Env
  for +to: M.Env
  for +c: String
  {Maybe.is_some(&2, List<&2, M.Run>, M.Prom.promote(h, from, to, c)) == Bool.and(M.Prom.edge(from, to), M.Prom.ran(h, from, c)) : Bool}

# Tofu plans: applying plan(desired, state) to the state gives the desired
# state, except that a kept resource is never deleted
# ---------------------------------------------------------------------

law plan_converges:
  for ss: List<&2, M.Slot>
  {M.Plan.same(M.Plan.apply(M.Plan.plan(ss), M.Plan.haves(ss)), M.Plan.goal(ss)) == True{} : Bool}

law plan_safe:
  for ss: List<&2, M.Slot>
  {M.Plan.safe(ss) == True{} : Bool}

# ssh access: the guard is silent iff every live key survives
# -----------------------------------------------------------

law access_silent:
  for live: List<&2, String>
  for +new: List<&2, String>
  {M.Nm.is_nil(M.Acc.report(live, new)) == M.Acc.subset(live, new) : Bool}

# Backups: more snapshots can only help, and every declared path must be
# covered
# ---------------------------------------------------------------------

law fresh_app:
  for +max: Nat
  for +ps: List<&2, String>
  for ss: List<&2, M.Snap>
  for -ts: List<&2, M.Snap>
  {M.Bk.fresh(max, ps, M.Bk.app(ss, ts)) == Bool.or(M.Bk.fresh(max, ps, ss), M.Bk.fresh(max, ps, ts)) : Bool}

law covers_app:
  for +have: List<&2, String>
  for ps: List<&2, String>
  for -qs: List<&2, String>
  {M.Bk.covers(have, M.Nm.app(ps, qs)) == Bool.and(M.Bk.covers(have, ps), M.Bk.covers(have, qs)) : Bool}

# Two copies: redundant means both are fresh, each within its own bound
law redundant_both:
  for +pmax: Nat
  for +mmax: Nat
  for +ps: List<&2, String>
  for p: List<&2, M.Snap>
  for m: List<&2, M.Snap>
  {M.Bk.redundant(pmax, mmax, ps, p, m) == Bool.and(M.Bk.fresh(pmax, ps, p), M.Bk.fresh(mmax, ps, m)) : Bool}

# the mirror catches up: after a copy, if the primary is fresh, so is the
# mirror, whatever it held before (delfos asleep for days included)
law copy_catches_up:
  for +max: Nat
  for +ps: List<&2, String>
  for +p: List<&2, M.Snap>
  for +m: List<&2, M.Snap>
  {Bool.or(Bool.not(M.Bk.fresh(max, ps, p)), M.Bk.fresh(max, ps, M.Bk.copy(p, m))) == True{} : Bool}

# and a copy never makes the mirror less fresh
law copy_keeps:
  for +max: Nat
  for +ps: List<&2, String>
  for +p: List<&2, M.Snap>
  for +m: List<&2, M.Snap>
  {Bool.or(Bool.not(M.Bk.fresh(max, ps, m)), M.Bk.fresh(max, ps, M.Bk.copy(p, m))) == True{} : Bool}

# Retention: pruning never changes whether the repo is fresh, whatever n is
# (n = 0 included): the last good snapshot is never forgotten
law prune_fresh:
  for +max: Nat
  for +ps: List<&2, String>
  for n: Nat
  for ss: List<&2, M.Snap>
  {M.Bk.fresh(max, ps, M.Bk.prune(max, ps, n, ss)) == M.Bk.fresh(max, ps, ss) : Bool}
