# The proofs of LAWS.bend.  Nothing here is trusted: `bend PROOF.bend
# --verdict` checks every def with Bend's checker, then again with the BendTT
# kernel (proven in Lean).
#
# A rewrite `%e : P` with e : {a == b} wants P (the goal with `_` where b
# is) and goes on with a there, so each lemma below states its simpler side
# first: {simple == complex} turns a complex term of the goal into the
# simple one.

import Base
import ./Model.bend as M
import ./LAWS.bend as Laws

# Booleans and lists
# ------------------

law L.and_assoc:
  for a: Bool
  for -b: Bool
  for -c: Bool
  {Bool.and(a, Bool.and(b, c)) == Bool.and(Bool.and(a, b), c) : Bool}

def L.and_assoc(a, b, c):
  match a:
    case True{}:
      {==}
    case False{}:
      {==}

law L.or_assoc:
  for a: Bool
  for -b: Bool
  for -c: Bool
  {Bool.or(a, Bool.or(b, c)) == Bool.or(Bool.or(a, b), c) : Bool}

def L.or_assoc(a, b, c):
  match a:
    case True{}:
      {==}
    case False{}:
      {==}

law L.app_assoc:
  for xs: List<&2, String>
  for -ys: List<&2, String>
  for -zs: List<&2, String>
  {M.Nm.app(M.Nm.app(xs, ys), zs) == M.Nm.app(xs, M.Nm.app(ys, zs)) : List<&2, String>}

def L.app_assoc(xs, ys, zs):
  match xs:
    case Nil{}:
      {==}
    case Con{h, t}:
      %L.app_assoc(t, ys, zs) : {h <> M.Nm.app(M.Nm.app(t, ys), zs) == h <> _ : List<&2, String>}
      {==}

law L.app_nil:
  for xs: List<&2, String>
  {M.Nm.app(xs, []) == xs : List<&2, String>}

def L.app_nil(xs):
  match xs:
    case Nil{}:
      {==}
    case Con{h, t}:
      %L.app_nil(t) : {h <> M.Nm.app(t, []) == h <> _ : List<&2, String>}
      {==}

law L.nil_app:
  for xs: List<&2, String>
  for -ys: List<&2, String>
  {M.Nm.is_nil(M.Nm.app(xs, ys)) == Bool.and(M.Nm.is_nil(xs), M.Nm.is_nil(ys)) : Bool}

def L.nil_app(xs, ys):
  match xs:
    case Nil{}:
      {==}
    case Con{h, t}:
      {==}

# putting x in front of r leaves the list empty iff it was empty and x was
# not put
law L.nil_put:
  for b: Bool
  for -x: String
  for -r: List<&2, String>
  {Bool.and(Bool.not(b), M.Nm.is_nil(r)) == M.Nm.is_nil(M.Nm.put(b, x, r)) : Bool}

def L.nil_put(b, x, r):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

law L.nil_put_not:
  for b: Bool
  for -x: String
  for -r: List<&2, String>
  {Bool.and(b, M.Nm.is_nil(r)) == M.Nm.is_nil(M.Nm.put(Bool.not(b), x, r)) : Bool}

def L.nil_put_not(b, x, r):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

law L.nil_tag:
  for -t: String
  for xs: List<&2, String>
  {M.Nm.is_nil(xs) == M.Nm.is_nil(M.Nm.tag(t, xs)) : Bool}

def L.nil_tag(t, xs):
  match xs:
    case Nil{}:
      {==}
    case Con{h, r}:
      {==}

law L.nil_inter:
  for xs: List<&2, String>
  for +ys: List<&2, String>
  {M.Nm.disjoint(xs, ys) == M.Nm.is_nil(M.Nm.inter(xs, ys)) : Bool}

def L.nil_inter(xs, ys):
  match xs:
    case Nil{}:
      {==}
    case Con{x, t}:
      %L.nil_put(M.Nm.elem(x, ys), x, M.Nm.inter(t, ys)) : {Bool.and(Bool.not(M.Nm.elem(x, ys)), M.Nm.disjoint(t, ys)) == _ : Bool}
      %L.nil_inter(t, ys) : {Bool.and(Bool.not(M.Nm.elem(x, ys)), M.Nm.disjoint(t, ys)) == Bool.and(Bool.not(M.Nm.elem(x, ys)), _) : Bool}
      {==}

law L.disj_app:
  for xs: List<&2, String>
  for -ys: List<&2, String>
  for +p: List<&2, String>
  {Bool.and(M.Nm.disjoint(xs, p), M.Nm.disjoint(ys, p)) == M.Nm.disjoint(M.Nm.app(xs, ys), p) : Bool}

def L.disj_app(xs, ys, p):
  match xs:
    case Nil{}:
      {==}
    case Con{x, t}:
      %L.disj_app(t, ys, p) : {Bool.and(Bool.and(Bool.not(M.Nm.elem(x, p)), M.Nm.disjoint(t, p)), M.Nm.disjoint(ys, p)) == Bool.and(Bool.not(M.Nm.elem(x, p)), _) : Bool}
      Equal.sym(Bool, Bool.and(Bool.not(M.Nm.elem(x, p)), Bool.and(M.Nm.disjoint(t, p), M.Nm.disjoint(ys, p))), Bool.and(Bool.and(Bool.not(M.Nm.elem(x, p)), M.Nm.disjoint(t, p)), M.Nm.disjoint(ys, p)), L.and_assoc(Bool.not(M.Nm.elem(x, p)), M.Nm.disjoint(t, p), M.Nm.disjoint(ys, p)))

# Pre-deploy checks
# -----------------

def Laws.check_pass(f):
  {==}

def Laws.check_both(a, b, f):
  {==}

def Laws.check_assoc(a, b, c, f):
  L.app_assoc(M.Check.run(a, f), M.Check.run(b, f), M.Check.run(c, f))

def Laws.check_unit(a, f):
  L.app_nil(M.Check.run(a, f))

def Laws.passes_both(a, b, f):
  L.nil_app(M.Check.run(a, f), M.Check.run(b, f))

# Scope
# -----

def Laws.scope_meaning(f):
  %L.nil_tag("scope: production host in tofu, deploy or ci: ", M.Nm.inter(M.Facts.acted(f), M.Host.prods(M.Facts.hosts(f)))) : {_ == M.Nm.disjoint(M.Facts.acted(f), M.Host.prods(M.Facts.hosts(f))) : Bool}
  %L.nil_inter(M.Facts.acted(f), M.Host.prods(M.Facts.hosts(f))) : {_ == M.Nm.disjoint(M.Facts.acted(f), M.Host.prods(M.Facts.hosts(f))) : Bool}
  {==}

def Laws.scope_split(tf, dp, ci, p):
  %L.disj_app(M.Nm.app(tf, dp), ci, p) : {_ == Bool.and(Bool.and(M.Nm.disjoint(tf, p), M.Nm.disjoint(dp, p)), M.Nm.disjoint(ci, p)) : Bool}
  %L.disj_app(tf, dp, p) : {Bool.and(_, M.Nm.disjoint(ci, p)) == Bool.and(Bool.and(M.Nm.disjoint(tf, p), M.Nm.disjoint(dp, p)), M.Nm.disjoint(ci, p)) : Bool}
  {==}

# Promotion
# ---------

law L.go_some:
  for b: Bool
  for -h: List<&2, M.Run>
  for -to: M.Env
  for -c: String
  {b == Maybe.is_some(&2, List<&2, M.Run>, M.Prom.go(b, h, to, c)) : Bool}

def L.go_some(b, h, to, c):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.never_prod(h, from, c):
  match from:
    case M.Dev{}:
      {==}
    case M.Stage{}:
      {==}
    case M.Prod{}:
      {==}

def Laws.promote_iff(h, from, to, c):
  %L.go_some(Bool.and(M.Prom.edge(from, to), M.Prom.ran(h, from, c)), h, to, c) : {_ == Bool.and(M.Prom.edge(from, to), M.Prom.ran(h, from, c)) : Bool}
  {==}

# Tofu plans
# ----------

law L.at_refl:
  for n: Nat
  {True{} == M.At.eq(n, n) : Bool}

def L.at_refl(n):
  match n:
    case 0n:
      {==}
    case 1n+p:
      L.at_refl(p)

# both sides present: stay when equal, update when not; either way the
# result agrees with what is wanted
law L.both:
  for b: Bool
  for +h: Nat
  for +w: Nat
  for e: {M.At.eq(h, w) == b : Bool}
  {True{} == M.Plan.same1(M.Plan.exec(M.Plan.both(b, w), Some{h}), Some{w}) : Bool}

def L.both(b, h, w, e):
  match b:
    case True{}:
      Equal.sym(Bool, M.At.eq(h, w), True{}, e)
    case False{}:
      L.at_refl(w)

law L.slot:
  for s: M.Slot
  {True{} == M.Plan.same1(M.Plan.exec(M.Plan.step(s), M.Plan.haves1(s)), M.Plan.goal1(s)) : Bool}

def L.slot(s):
  match s:
    case M.Slot{None{}, None{}, k}:
      {==}
    case M.Slot{None{}, Some{w}, k}:
      L.at_refl(w)
    case M.Slot{Some{h}, None{}, True{}}:
      L.at_refl(h)
    case M.Slot{Some{h}, None{}, False{}}:
      {==}
    case M.Slot{Some{+h}, Some{+w}, k}:
      L.both(M.At.eq(h, w), h, w, {==})

def Laws.plan_converges(ss):
  match ss:
    case Nil{}:
      {==}
    case Con{s, rest}:
      %L.slot(s) : {Bool.and(_, M.Plan.same(M.Plan.apply(M.Plan.plan(rest), M.Plan.haves(rest)), M.Plan.goal(rest))) == True{} : Bool}
      Laws.plan_converges(rest)

law L.both_nd:
  for b: Bool
  for -w: Nat
  {True{} == Bool.not(M.Act.is_delete(M.Plan.both(b, w))) : Bool}

def L.both_nd(b, w):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

law L.safe1:
  for s: M.Slot
  {True{} == Bool.not(Bool.and(M.Slot.keep(s), M.Act.is_delete(M.Plan.step(s)))) : Bool}

def L.safe1(s):
  match s:
    case M.Slot{None{}, None{}, True{}}:
      {==}
    case M.Slot{None{}, None{}, False{}}:
      {==}
    case M.Slot{None{}, Some{w}, True{}}:
      {==}
    case M.Slot{None{}, Some{w}, False{}}:
      {==}
    case M.Slot{Some{h}, None{}, True{}}:
      {==}
    case M.Slot{Some{h}, None{}, False{}}:
      {==}
    case M.Slot{Some{+h}, Some{+w}, True{}}:
      L.both_nd(M.At.eq(h, w), w)
    case M.Slot{Some{h}, Some{w}, False{}}:
      {==}

def Laws.plan_safe(ss):
  match ss:
    case Nil{}:
      {==}
    case Con{s, rest}:
      %L.safe1(s) : {Bool.and(_, M.Plan.safe(rest)) == True{} : Bool}
      Laws.plan_safe(rest)

# ssh access
# ----------

def Laws.access_silent(live, new):
  match live:
    case Nil{}:
      {==}
    case Con{x, xs}:
      %L.nil_put_not(M.Nm.elem(x, new), x, M.Acc.report(xs, new)) : {_ == Bool.and(M.Nm.elem(x, new), M.Acc.subset(xs, new)) : Bool}
      %Laws.access_silent(xs, new) : {Bool.and(M.Nm.elem(x, new), M.Nm.is_nil(M.Acc.report(xs, new))) == Bool.and(M.Nm.elem(x, new), _) : Bool}
      {==}

# Backups
# -------

def Laws.fresh_app(max, ps, ss, ts):
  match ss:
    case Nil{}:
      {==}
    case Con{s, t}:
      %Equal.sym(Bool, M.Bk.fresh(max, ps, M.Bk.app(t, ts)), Bool.or(M.Bk.fresh(max, ps, t), M.Bk.fresh(max, ps, ts)), Laws.fresh_app(max, ps, t, ts)) : {Bool.or(M.Bk.good(max, ps, s), _) == Bool.or(Bool.or(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, t)), M.Bk.fresh(max, ps, ts)) : Bool}
      L.or_assoc(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, t), M.Bk.fresh(max, ps, ts))

def Laws.covers_app(have, ps, qs):
  match ps:
    case Nil{}:
      {==}
    case Con{p, rest}:
      %Equal.sym(Bool, M.Bk.covers(have, M.Nm.app(rest, qs)), Bool.and(M.Bk.covers(have, rest), M.Bk.covers(have, qs)), Laws.covers_app(have, rest, qs)) : {Bool.and(M.Nm.elem(p, have), _) == Bool.and(Bool.and(M.Nm.elem(p, have), M.Bk.covers(have, rest)), M.Bk.covers(have, qs)) : Bool}
      L.and_assoc(M.Nm.elem(p, have), M.Bk.covers(have, rest), M.Bk.covers(have, qs))

# Two copies
# ----------

def Laws.redundant_both(pmax, mmax, ps, p, m):
  {==}

law L.or_not_or:
  for a: Bool
  for c: Bool
  {Bool.or(Bool.not(a), Bool.or(c, a)) == True{} : Bool}

def L.or_not_or(a, c):
  match a:
    case True{}:
      match c:
        case True{}:
          {==}
        case False{}:
          {==}
    case False{}:
      {==}

law L.or_not_or_l:
  for a: Bool
  for c: Bool
  {Bool.or(Bool.not(a), Bool.or(a, c)) == True{} : Bool}

def L.or_not_or_l(a, c):
  match a:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.copy_catches_up(max, ps, p, m):
  %Equal.sym(Bool, M.Bk.fresh(max, ps, M.Bk.app(m, p)), Bool.or(M.Bk.fresh(max, ps, m), M.Bk.fresh(max, ps, p)), Laws.fresh_app(max, ps, m, p)) : {Bool.or(Bool.not(M.Bk.fresh(max, ps, p)), _) == True{} : Bool}
  L.or_not_or(M.Bk.fresh(max, ps, p), M.Bk.fresh(max, ps, m))

def Laws.copy_keeps(max, ps, p, m):
  %Equal.sym(Bool, M.Bk.fresh(max, ps, M.Bk.app(m, p)), Bool.or(M.Bk.fresh(max, ps, m), M.Bk.fresh(max, ps, p)), Laws.fresh_app(max, ps, m, p)) : {Bool.or(Bool.not(M.Bk.fresh(max, ps, m)), _) == True{} : Bool}
  L.or_not_or_l(M.Bk.fresh(max, ps, m), M.Bk.fresh(max, ps, p))

# Retention
# ---------

law L.and_self:
  for a: Bool
  {a == Bool.and(a, a) : Bool}

def L.and_self(a):
  match a:
    case True{}:
      {==}
    case False{}:
      {==}

# keeping s or not, as freshness sees it
law L.keep1:
  for b: Bool
  for +max: Nat
  for +ps: List<&2, String>
  for s: M.Snap
  for r: List<&2, M.Snap>
  {Bool.or(Bool.and(b, M.Bk.good(max, ps, s)), M.Bk.fresh(max, ps, r)) == M.Bk.fresh(max, ps, M.Bk.keep1(b, s, r)) : Bool}

def L.keep1(b, max, ps, s, r):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.prune_fresh(max, ps, n, ss):
  match n ss:
    case 0n Con{+s, +rest}:
      %L.keep1(M.Bk.good(max, ps, s), max, ps, s, M.Bk.prune(max, ps, 0n, rest)) : {_ == Bool.or(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, rest)) : Bool}
      %L.and_self(M.Bk.good(max, ps, s)) : {Bool.or(_, M.Bk.fresh(max, ps, M.Bk.prune(max, ps, 0n, rest))) == Bool.or(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, rest)) : Bool}
      %Laws.prune_fresh(max, ps, 0n, rest) : {Bool.or(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, M.Bk.prune(max, ps, 0n, rest))) == Bool.or(M.Bk.good(max, ps, s), _) : Bool}
      {==}
    case 1n+k Con{+s, +rest}:
      %Laws.prune_fresh(max, ps, k, rest) : {Bool.or(M.Bk.good(max, ps, s), M.Bk.fresh(max, ps, M.Bk.prune(max, ps, k, rest))) == Bool.or(M.Bk.good(max, ps, s), _) : Bool}
      {==}
    case _ Nil{}:
      {==}
