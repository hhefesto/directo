# What directo's infrastructure means (Conal Elliott's denotational design):
# each thing gets a meaning first, and every operation is defined by what it
# does to that meaning.  LAWS.bend states what must hold of these meanings,
# PROOF.bend proves it, and Check.bend checks the facts pulled out of the
# flake (infra/facts.nix) against them.
#
#   pre-deploy checks  config -> list of failures; Both is ++, Pass is []
#   scope              (tofu ++ deploy ++ ci) shares no name with production
#   topology           addresses are distinct; a DNS record names its host's
#                      address; tofu's hosts are the hosts marked tofu
#   backup copies      where the copies are: none on production, no two on
#                      one host, a primary and a mirror both there
#   promotion          environment -> commits it ran; only dev -> stage
#                      moves (stage: production's profile in VMs on
#                      olimpo), and only a commit that ran on dev; nothing
#                      reaches prod
#   tofu plans         resource -> attributes; applying the plan gives the
#                      desired state, except a kept resource is never deleted
#   ssh access         the guard reports live minus new; silent iff live is
#                      a subset of new
#   backups            fresh iff some snapshot young enough covers every path;
#                      the mirror's copy is the primary's snapshots added to
#                      its own; pruning keeps the newest n and every good one
#
# The proofs cover these meanings and the facts handed to them.  The Nix that
# pulls the facts out of the flake is trusted, not verified.

import Base

# Names
# -----

def Nm.elem(+x: String, ys: List<&2, String>) -> Bool:
  match ys:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(x, h), Nm.elem(x, t))

def Nm.is_nil(xs: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      True{}
    case Con{h, t}:
      False{}

def Nm.app(xs: List<&2, String>, ys: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      h <> Nm.app(t, ys)

# x in front of r when hit, else r
def Nm.put(hit: Bool, x: String, r: List<&2, String>) -> List<&2, String>:
  match hit:
    case True{}:
      x <> r
    case False{}:
      r

# the names of xs that are in ys
def Nm.inter(xs: List<&2, String>, +ys: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+x, t}:
      Nm.put(Nm.elem(x, ys), x, Nm.inter(t, ys))

# the names of xs that are not in ys
def Nm.minus(xs: List<&2, String>, +ys: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+x, t}:
      Nm.put(Bool.not(Nm.elem(x, ys)), x, Nm.minus(t, ys))

def Nm.disjoint(xs: List<&2, String>, +ys: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      True{}
    case Con{x, t}:
      Bool.and(Bool.not(Nm.elem(x, ys)), Nm.disjoint(t, ys))

# each name of xs prefixed by tag (what a rule reports)
def Nm.tag(+tag: String, xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{x, t}:
      (tag ++ x) <> Nm.tag(tag, t)

# Facts: what infra/facts.nix pulls out of the flake
# --------------------------------------------------

# a host of topology.nix: its name, whether it is production, whether
# OpenTofu declares it, and its address ("" while the provider has not
# assigned one)
type Host is Data:
  Host{name: String, prod: Bool, tofu: Bool, ip: String}

# a DNS record OpenTofu declares: its name, the host it points at, and the
# address it points at
type Dns is Data:
  Dns{name: String, host: String, ip: String}

# a backup copy: the host it is on, and its role ("primary": olimpo, which
# pulls from production; "mirror": delfos, which copies the primary)
type Copy is Data:
  Copy{host: String, role: String}

type Facts is Data:
  Facts{
    hosts: List<&2, Host>,
    tofu: List<&2, String>,
    deploy: List<&2, String>,
    ci: List<&2, String>,
    dns: List<&2, Dns>,
    copies: List<&2, Copy>
  }

def Host.names(hs: List<&2, Host>) -> List<&2, String>:
  match hs:
    case Nil{}:
      []
    case Con{Host{n, p, t, i}, rest}:
      n <> Host.names(rest)

def Host.pick(keep: Bool, n: String, r: List<&2, String>) -> List<&2, String>:
  Nm.put(keep, n, r)

def Host.prods(hs: List<&2, Host>) -> List<&2, String>:
  match hs:
    case Nil{}:
      []
    case Con{Host{n, p, t, i}, rest}:
      Host.pick(p, n, Host.prods(rest))

def Host.tofus(hs: List<&2, Host>) -> List<&2, String>:
  match hs:
    case Nil{}:
      []
    case Con{Host{n, p, t, i}, rest}:
      Host.pick(t, n, Host.tofus(rest))

# the addresses assigned so far
def Host.ips(hs: List<&2, Host>) -> List<&2, String>:
  match hs:
    case Nil{}:
      []
    case Con{Host{n, p, t, +i}, rest}:
      Host.pick(Bool.not(String.is_empty(i)), i, Host.ips(rest))

# the address of host n, "" if none
def Host.ip_of(+n: String, hs: List<&2, Host>) -> String:
  match hs:
    case Nil{}:
      ""
    case Con{Host{m, p, t, i}, rest}:
      Bool.pick(String, String.eq(n, m), i, Host.ip_of(n, rest))

# the names that occur twice or more in xs (each repeat once per extra copy)
def Nm.dups(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+x, +t}:
      Nm.put(Nm.elem(x, t), x, Nm.dups(t))

# DNS records whose address is not their host's address
def Dns.wrong(ds: List<&2, Dns>, +hs: List<&2, Host>) -> List<&2, String>:
  match ds:
    case Nil{}:
      []
    case Con{Dns{+n, h, +i}, rest}:
      Nm.put(Bool.not(String.eq(i, Host.ip_of(h, hs))), n, Dns.wrong(rest, hs))

# Pre-deploy checks
# -----------------

# a check names its failures; a passing check names none
type Rule is Data:
  # no production host is declared by OpenTofu, deployed by deploy-rs or
  # built by CI
  Scope{}
  # no two hosts share an address
  Distinct{}
  # every DNS record points at its host's address
  DnsMatch{}
  # OpenTofu declares exactly the hosts topology.nix marks tofu
  TofuIsNix{}
  # deploy-rs and CI name only hosts of topology.nix
  Known{}
  # the backup copies: none on a production host, no two on one host, and
  # both a primary and a mirror
  Copies{}

def Facts.hosts(f: Facts) -> List<&2, Host>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      hs

def Facts.tofu(f: Facts) -> List<&2, String>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      tf

def Facts.deploy(f: Facts) -> List<&2, String>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      dp

def Facts.ci(f: Facts) -> List<&2, String>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      ci

def Facts.dns(f: Facts) -> List<&2, Dns>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      ds

def Facts.copies(f: Facts) -> List<&2, Copy>:
  match f:
    case Facts{hs, tf, dp, ci, ds, cs}:
      cs

def Copy.hosts(cs: List<&2, Copy>) -> List<&2, String>:
  match cs:
    case Nil{}:
      []
    case Con{Copy{h, r}, rest}:
      h <> Copy.hosts(rest)

def Copy.roles(cs: List<&2, Copy>) -> List<&2, String>:
  match cs:
    case Nil{}:
      []
    case Con{Copy{h, r}, rest}:
      r <> Copy.roles(rest)

# the roles a backup must have a copy in
def Copy.needed() -> List<&2, String>:
  ["primary", "mirror"]

# every name tofu, deploy-rs or CI acts on
def Facts.acted(+f: Facts) -> List<&2, String>:
  Nm.app(Nm.app(Facts.tofu(f), Facts.deploy(f)), Facts.ci(f))

def Rule.run(r: Rule, +f: Facts) -> List<&2, String>:
  match r:
    case Scope{}:
      Nm.tag("scope: production host in tofu, deploy or ci: ",
        Nm.inter(Facts.acted(f), Host.prods(Facts.hosts(f))))
    case Distinct{}:
      Nm.tag("topology: address used twice: ", Nm.dups(Host.ips(Facts.hosts(f))))
    case DnsMatch{}:
      Nm.tag("topology: DNS record off its host's address: ",
        Dns.wrong(Facts.dns(f), Facts.hosts(f)))
    case TofuIsNix{}:
      Nm.app(
        Nm.tag("topology: tofu lacks host: ",
          Nm.minus(Host.tofus(Facts.hosts(f)), Facts.tofu(f))),
        Nm.tag("topology: tofu has undeclared host: ",
          Nm.minus(Facts.tofu(f), Host.tofus(Facts.hosts(f)))))
    case Known{}:
      Nm.tag("topology: unknown host in deploy or ci: ",
        Nm.minus(Nm.app(Facts.deploy(f), Facts.ci(f)), Host.names(Facts.hosts(f))))
    case Copies{}:
      Nm.app(
        Nm.tag("backups: copy on a production host: ",
          Nm.inter(Copy.hosts(Facts.copies(f)), Host.prods(Facts.hosts(f)))),
        Nm.app(
          Nm.tag("backups: two copies on one host: ", Nm.dups(Copy.hosts(Facts.copies(f)))),
          Nm.tag("backups: no copy that is the ", Nm.minus(Copy.needed(), Copy.roles(Facts.copies(f))))))

# a check is built from rules; its meaning is the failures it names
type Check is Data:
  Pass{}
  One{rule: Rule}
  Both{a: Check, b: Check}

def Check.run(c: Check, +f: Facts) -> List<&2, String>:
  match c:
    case Pass{}:
      []
    case One{r}:
      Rule.run(r, f)
    case Both{a, b}:
      Nm.app(Check.run(a, f), Check.run(b, f))

def Check.passes(c: Check, +f: Facts) -> Bool:
  Nm.is_nil(Check.run(c, f))

# every rule, the check infra/facts.nix's facts must pass
def Check.all() -> Check:
  Both{Both{Both{One{Scope{}}, One{Distinct{}}}, Both{Both{One{DnsMatch{}}, One{TofuIsNix{}}}, One{Known{}}}}, One{Copies{}}}

# Promotion
# ---------

type Env is Data:
  Dev{}
  Stage{}
  Prod{}

def Env.eq(a: Env, b: Env) -> Bool:
  match a b:
    case Dev{} Dev{}:
      True{}
    case Stage{} Stage{}:
      True{}
    case Prod{} Prod{}:
      True{}
    case _ _:
      False{}

# a run: a commit that was deployed to, and passed its checks on, an env
type Run is Data:
  Run{env: Env, commit: String}

def Prom.ran(h: List<&2, Run>, +e: Env, +c: String) -> Bool:
  match h:
    case Nil{}:
      False{}
    case Con{Run{f, d}, rest}:
      Bool.or(Bool.and(Env.eq(e, f), String.eq(c, d)), Prom.ran(rest, e, c))

# the one move: dev to stage.  Nothing moves to production: a person deploys
# it (enc's deploy-xty, after `nix run .#stage` passed).
def Prom.edge(from: Env, to: Env) -> Bool:
  match from to:
    case Dev{} Stage{}:
      True{}
    case _ _:
      False{}

def Prom.go(ok: Bool, +h: List<&2, Run>, to: Env, c: String) -> Maybe<&2, List<&2, Run>>:
  match ok:
    case True{}:
      Some{Run{to, c} <> h}
    case False{}:
      None{}

def Prom.promote(+h: List<&2, Run>, +from: Env, +to: Env, +c: String) -> Maybe<&2, List<&2, Run>>:
  Prom.go(Bool.and(Prom.edge(from, to), Prom.ran(h, from, c)), h, to, c)

# Tofu plans
# ----------

# one resource: what it has now, what is wanted, and whether it is kept
# (prevent_destroy).  An attribute set is a Nat, its hash.
type Slot is Data:
  Slot{have: Maybe<&2, Nat>, want: Maybe<&2, Nat>, keep: Bool}

type Act is Data:
  Stay{}
  Create{v: Nat}
  Update{v: Nat}
  Delete{}
  Refuse{}

def At.eq(a: Nat, b: Nat) -> Bool:
  match a b:
    case 0n 0n:
      True{}
    case 1n+p 1n+q:
      At.eq(p, q)
    case _ _:
      False{}

def Plan.both(same: Bool, w: Nat) -> Act:
  match same:
    case True{}:
      Stay{}
    case False{}:
      Update{w}

def Plan.gone(keep: Bool) -> Act:
  match keep:
    case True{}:
      Refuse{}
    case False{}:
      Delete{}

def Plan.step(s: Slot) -> Act:
  match s:
    case Slot{None{}, None{}, k}:
      Stay{}
    case Slot{None{}, Some{w}, k}:
      Create{w}
    case Slot{Some{h}, None{}, k}:
      Plan.gone(k)
    case Slot{Some{+h}, Some{+w}, k}:
      Plan.both(At.eq(h, w), w)

def Plan.plan(ss: List<&2, Slot>) -> List<&2, Act>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      Plan.step(s) <> Plan.plan(rest)

def Plan.exec(a: Act, h: Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match a:
    case Stay{}:
      h
    case Create{v}:
      Some{v}
    case Update{v}:
      Some{v}
    case Delete{}:
      None{}
    case Refuse{}:
      h

def Plan.apply(as: List<&2, Act>, hs: List<&2, Maybe<&2, Nat>>) -> List<&2, Maybe<&2, Nat>>:
  match as hs:
    case Con{a, ra} Con{h, rh}:
      Plan.exec(a, h) <> Plan.apply(ra, rh)
    case _ rh:
      rh

def Plan.haves1(s: Slot) -> Maybe<&2, Nat>:
  match s:
    case Slot{h, w, k}:
      h

def Plan.haves(ss: List<&2, Slot>) -> List<&2, Maybe<&2, Nat>>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      Plan.haves1(s) <> Plan.haves(rest)

# what applying the plan must leave: what is wanted, except that a kept
# resource that is not wanted any more stays as it is
def Plan.goal1(s: Slot) -> Maybe<&2, Nat>:
  match s:
    case Slot{Some{h}, None{}, True{}}:
      Some{h}
    case Slot{h, w, k}:
      w

def Plan.goal(ss: List<&2, Slot>) -> List<&2, Maybe<&2, Nat>>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      Plan.goal1(s) <> Plan.goal(rest)

def Plan.same1(a: Maybe<&2, Nat>, b: Maybe<&2, Nat>) -> Bool:
  match a b:
    case None{} None{}:
      True{}
    case Some{x} Some{y}:
      At.eq(x, y)
    case _ _:
      False{}

def Plan.same(xs: List<&2, Maybe<&2, Nat>>, ys: List<&2, Maybe<&2, Nat>>) -> Bool:
  match xs ys:
    case Nil{} Nil{}:
      True{}
    case Con{x, rx} Con{y, ry}:
      Bool.and(Plan.same1(x, y), Plan.same(rx, ry))
    case _ _:
      False{}

def Act.is_delete(a: Act) -> Bool:
  match a:
    case Delete{}:
      True{}
    case _:
      False{}

def Slot.keep(s: Slot) -> Bool:
  match s:
    case Slot{h, w, k}:
      k

# no kept resource is deleted
def Plan.safe(ss: List<&2, Slot>) -> Bool:
  match ss:
    case Nil{}:
      True{}
    case Con{+s, rest}:
      Bool.and(Bool.not(Bool.and(Slot.keep(s), Act.is_delete(Plan.step(s)))), Plan.safe(rest))

# ssh access
# ----------

# the keys the guard reports: live ones the new configuration drops
def Acc.report(live: List<&2, String>, +new: List<&2, String>) -> List<&2, String>:
  match live:
    case Nil{}:
      []
    case Con{+x, xs}:
      Nm.put(Bool.not(Nm.elem(x, new)), x, Acc.report(xs, new))

def Acc.subset(live: List<&2, String>, +new: List<&2, String>) -> Bool:
  match live:
    case Nil{}:
      True{}
    case Con{x, xs}:
      Bool.and(Nm.elem(x, new), Acc.subset(xs, new))

# Backups
# -------

# a snapshot: its age in hours, and the paths it holds
type Snap is Data:
  Snap{age: Nat, paths: List<&2, String>}

def Bk.covers(+have: List<&2, String>, ps: List<&2, String>) -> Bool:
  match ps:
    case Nil{}:
      True{}
    case Con{p, rest}:
      Bool.and(Nm.elem(p, have), Bk.covers(have, rest))

def Bk.good(+max: Nat, +ps: List<&2, String>, s: Snap) -> Bool:
  match s:
    case Snap{a, have}:
      Bool.and(Nat.is_le(a, max), Bk.covers(have, ps))

def Bk.app(xs: List<&2, Snap>, ys: List<&2, Snap>) -> List<&2, Snap>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      h <> Bk.app(t, ys)

def Bk.fresh(+max: Nat, +ps: List<&2, String>, ss: List<&2, Snap>) -> Bool:
  match ss:
    case Nil{}:
      False{}
    case Con{s, rest}:
      Bool.or(Bk.good(max, ps, s), Bk.fresh(max, ps, rest))

# Two copies: the primary (olimpo) young enough for pmax hours and the mirror
# (delfos) for mmax.  A laptop is often off at 02:15, so its bound is looser.
def Bk.redundant(+pmax: Nat, +mmax: Nat, +ps: List<&2, String>, p: List<&2, Snap>, m: List<&2, Snap>) -> Bool:
  Bool.and(Bk.fresh(pmax, ps, p), Bk.fresh(mmax, ps, m))

# the mirror after `restic copy` from the primary: its own snapshots, and
# every one of the primary's (restic skips those it has, which changes no
# answer about freshness)
def Bk.copy(p: List<&2, Snap>, m: List<&2, Snap>) -> List<&2, Snap>:
  Bk.app(m, p)

def Bk.keep1(b: Bool, s: Snap, r: List<&2, Snap>) -> List<&2, Snap>:
  match b:
    case True{}:
      s <> r
    case False{}:
      r

# Retention (the snapshots newest first): keep the newest n, and past them
# every snapshot that is still good (young enough, every path).  Only what
# is old or incomplete, and not among the newest n, is forgotten.
def Bk.prune(+max: Nat, +ps: List<&2, String>, n: Nat, ss: List<&2, Snap>) -> List<&2, Snap>:
  match n ss:
    case 0n Con{+s, rest}:
      Bk.keep1(Bk.good(max, ps, s), s, Bk.prune(max, ps, 0n, rest))
    case 1n+k Con{s, rest}:
      s <> Bk.prune(max, ps, k, rest)
    case _ Nil{}:
      []
