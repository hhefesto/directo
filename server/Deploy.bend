import Base

# Deploying the backend without taking the site down: the pure parts of
# directo-roll (Roll.bend), whose laws DEPLOY.bend states and
# DEPLOY_PROOF.bend proves.
#
# The machine. nginx sends /api/ to two instances of the backend, A and B
# (the module's ports.backend and ports.backendB), and passes a request on
# to the other when one refuses it. A deploy switches the system without
# restarting either; directo-roll then
#
# 1. refuses the release if a migration new to it is a contract (below):
#    nothing is run, both instances go on serving the release they run;
# 2. runs the release's migrations (directo-migrate);
# 3. restarts the instances one at a time, by Roll.next, until both run the
#    new release and answer their health check.
#
# nginx passes a request an instance refuses (or drops before answering,
# for a GET) to the other one, and never marks an instance down for it
# (max_fails=0, nixosModules/default.nix): the site answers while either
# instance does. That is nginx's part, not proven here; the rehearsal (the
# flake check) measures it.
#
# Roll.next is the whole of step 3's choice: directo-roll looks at both
# instances (up: answers GET /api/products with 200; fresh: restarted by
# this roll, for this release), does what Roll.next says, and looks again.

# An instance, as the roll sees it
type Inst is Data:
  Inst{up: Bool, fresh: Bool}

type Act is Data:
  RestartA{}
  RestartB{}
  Await{}
  Rolled{}

# Some instance answers: the site is up
def Roll.serving(a: Inst, b: Inst) -> Bool:
  match a b:
    case Inst{au, af} Inst{bu, bf}:
      au || bu

def Roll.up(i: Inst) -> Bool:
  match i:
    case Inst{u, f}:
      u

# restarted by this roll and not answering yet
def Roll.coming(i: Inst) -> Bool:
  match i:
    case Inst{u, f}:
      f && Bool.not(u)

# B is stale: restart it if A answers (or B does not, so that restarting it
# loses nothing); else A is the one down, and restarting it loses nothing
def Roll.b_first(safe: Bool) -> Act:
  match safe:
    case True{}:
      RestartB{}
    case False{}:
      RestartA{}

def Roll.both(a: Inst, b: Inst) -> Act:
  match a b:
    case Inst{au, False{}} Inst{bu, True{}}:
      RestartA{}
    case Inst{au, True{}} Inst{bu, True{}}:
      Rolled{}
    case Inst{au, af} Inst{bu, False{}}:
      Roll.b_first(au || Bool.not(bu))

def Roll.pick(wait: Bool, a: Inst, b: Inst) -> Act:
  match wait:
    case True{}:
      Await{}
    case False{}:
      Roll.both(a, b)

# What to do next: wait while a restarted instance is not up yet; else
# restart a stale one whose restart loses nothing; else done
def Roll.next(+a: Inst, +b: Inst) -> Act:
  Roll.pick(Roll.coming(a) || Roll.coming(b), a, b)

# Is the site up while the act's instance is down
def Roll.during(act: Act, +a: Inst, +b: Inst) -> Bool:
  match act:
    case RestartA{}:
      Roll.up(b)
    case RestartB{}:
      Roll.up(a)
    case Await{}:
      Roll.serving(a, b)
    case Rolled{}:
      Roll.serving(a, b)

def Roll.restarts(act: Act) -> Bool:
  match act:
    case RestartA{}:
      True{}
    case RestartB{}:
      True{}
    case Await{}:
      False{}
    case Rolled{}:
      False{}

def Roll.is_done(act: Act) -> Bool:
  match act:
    case Rolled{}:
      True{}
    case _:
      False{}

def Roll.is_wait(act: Act) -> Bool:
  match act:
    case Await{}:
      True{}
    case _:
      False{}

# the restarted instance was fresh already (a restart for nothing)
def Roll.again(act: Act, a: Inst, b: Inst) -> Bool:
  match act a b:
    case RestartA{} Inst{au, af} Inst{bu, bf}:
      af
    case RestartB{} Inst{au, af} Inst{bu, bf}:
      bf
    case _ _ _:
      False{}

def Roll.finished(a: Inst, b: Inst) -> Bool:
  match a b:
    case Inst{au, af} Inst{bu, bf}:
      au && af && bu && bf

# a restarted instance comes up
def Roll.rise(i: Inst) -> Inst:
  match i:
    case Inst{u, True{}}:
      Inst{True{}, True{}}
    case Inst{u, False{}}:
      Inst{u, False{}}

# The roll against a machine where every restart works: a restarted
# instance is down at once, and up by the next look. True iff, within n
# looks, the roll is done and the site was up at every one of them
def Roll.run(n: Nat, act: Act, +a: Inst, +b: Inst) -> Bool:
  match n act:
    case 0n _:
      False{}
    case 1n+p RestartA{}:
      Roll.up(b) && Roll.run(p, Roll.next(Inst{False{}, True{}}, b), Inst{False{}, True{}}, b)
    case 1n+p RestartB{}:
      Roll.up(a) && Roll.run(p, Roll.next(a, Inst{False{}, True{}}), a, Inst{False{}, True{}})
    case 1n+p Await{}:
      Roll.serving(a, b) && Roll.run(p, Roll.next(Roll.rise(a), Roll.rise(b)), Roll.rise(a), Roll.rise(b))
    case 1n+p Rolled{}:
      Roll.serving(a, b)

def Roll.sim(n: Nat, +a: Inst, +b: Inst) -> Bool:
  Roll.run(n, Roll.next(a, b), a, b)

# The migrations gate
# -------------------
#
# During step 3 the old release and the new one both run on the migrated
# database, and going back to the old one means running it there too. A
# migration new to the release is refused when any statement of it is a
# contract: one the old release may not survive. A statement is a contract
# when it drops or renames something (a column, table, view, type,
# function, trigger, a default), changes a column's type, makes a column NOT
# NULL (or adds one NOT NULL without a default), adds a constraint, or
# deletes rows (TRUNCATE, DELETE FROM). Everything else (CREATE, ADD COLUMN
# nullable or with a default, CREATE INDEX, INSERT, UPDATE, DROP NOT NULL,
# DROP CONSTRAINT, DROP INDEX) is an expansion: the old code reads all it
# read before. A contract ships in the release after the one that stopped
# reading what it drops and announced it (Gate.judge): expand, then
# contract.
#
# A statement is matched as text, after its comments are cut ("--" to the
# end of its line), its spaces made one and its letters small: the words
# are looked for anywhere in it, so a contract can be refused for nothing
# (a word in a string), never let through by a match on its words.

def Gate.has(+s: String, ws: List<&2, String>) -> Bool:
  match ws:
    case Nil{}:
      False{}
    case Con{w, rest}:
      String.contains(s, w) || Gate.has(s, rest)

def Gate.words() -> List<&2, String>:
  ["drop column", "drop table", "drop schema", "drop view", "drop materialized", "drop type",
   "drop function", "drop trigger", "drop default", "drop sequence", "rename", "truncate",
   "delete from", "set not null", "add constraint", "set data type"]

# a statement (cut, squashed, small) the old release may not survive
def Gate.contract(+s: String) -> Bool:
  Gate.has(s, Gate.words())
    || (String.contains(s, "alter column") && String.contains(s, " type "))
    || (String.contains(s, "add column") && String.contains(s, "not null") && Bool.not(String.contains(s, "default")))

# a line up to its "--" comment
def Gate.uncom.if(dash: Bool, h: Char, rest: String) -> String:
  match dash:
    case True{}:
      SNil{}
    case False{}:
      SCon{h, rest}

def Gate.uncom(+s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{h, t}:
      Gate.uncom.if(String.starts_with(SCon{h, t}, "--"), h, Gate.uncom(t))

def Gate.uncoms(ls: List<&2, String>) -> List<&2, String>:
  match ls:
    case Nil{}:
      []
    case Con{+l, rest}:
      Gate.uncom(l) <> Gate.uncoms(rest)

# white space as one blank
def Gate.blank.if(sp: Bool, c: Char) -> Char:
  match sp:
    case True{}:
      ' '
    case False{}:
      c

def Gate.blank(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{+h, t}:
      SCon{Gate.blank.if(Char.is_space(h), h), Gate.blank(t)}

def Gate.full.put(s: String, rest: List<&2, String>, empty: Bool) -> List<&2, String>:
  match empty:
    case True{}:
      rest
    case False{}:
      s <> rest

def Gate.full(ws: List<&2, String>) -> List<&2, String>:
  match ws:
    case Nil{}:
      []
    case Con{+w, rest}:
      Gate.full.put(w, Gate.full(rest), String.is_empty(w))

# a statement's words, one blank between them, small letters
def Gate.squash(s: String) -> String:
  String.to_lower(String.join(Gate.full(String.split(Gate.blank(s), ' ')), " "))

def Gate.squashes(ss: List<&2, String>) -> List<&2, String>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      Gate.squash(s) <> Gate.squashes(rest)

# a migration's statements: comments cut, split at ";", squashed, the empty
# ones dropped
def Gate.stmts(text: String) -> List<&2, String>:
  Gate.full(Gate.squashes(String.split(String.join(Gate.uncoms(String.lines(text)), " "), ';')))

def Gate.app(xs: List<&2, String>, ys: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      ys
    case Con{h, t}:
      h <> Gate.app(t, ys)

def Gate.keep(bad: Bool, s: String, rest: List<&2, String>) -> List<&2, String>:
  match bad:
    case True{}:
      s <> rest
    case False{}:
      rest

# the contracts among statements
def Gate.bad(ss: List<&2, String>) -> List<&2, String>:
  match ss:
    case Nil{}:
      []
    case Con{+s, rest}:
      Gate.keep(Gate.contract(s), s, Gate.bad(rest))

def Gate.tag(+name: String, ss: List<&2, String>) -> List<&2, String>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      (name ++ ": " ++ s) <> Gate.tag(name, rest)

# One migration (its file name and text): its contracts, each "NAME: statement"
def Gate.refused(+name: String, text: String) -> List<&2, String>:
  Gate.tag(name, Gate.bad(Gate.stmts(text)))

# A contract may still ship when the old release announced it: that release
# holds the same text back (its bundle's share/directo/held/), as it reads
# nothing the contract drops. So a contract takes two releases: the first
# stops reading and holds it, the next one runs it. An unannounced contract
# is refused.
def Gate.judge(announced: Bool, +name: String, text: String) -> List<&2, String>:
  match announced:
    case True{}:
      []
    case False{}:
      Gate.refused(name, text)

def Gate.elem(+x: String, ys: List<&2, String>) -> Bool:
  match ys:
    case Nil{}:
      False{}
    case Con{y, rest}:
      String.eq(x, y) || Gate.elem(x, rest)

def Gate.new.put(+x: String, rest: List<&2, String>, old: Bool) -> List<&2, String>:
  match old:
    case True{}:
      rest
    case False{}:
      x <> rest

# the migrations of the new release that the old one did not have, by name
def Gate.new(ns: List<&2, String>, +olds: List<&2, String>) -> List<&2, String>:
  match ns:
    case Nil{}:
      []
    case Con{+n, rest}:
      Gate.new.put(n, Gate.new(rest, olds), Gate.elem(n, olds))
