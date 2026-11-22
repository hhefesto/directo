import Base
import ../../bend-json/Json.bend as J

# Pg: PostgreSQL through psql (postgresql-simple's job in the Haskell
# backend), run as a program by Process.run, as mugen-app first ran
# cmark-gfm. A pure-Bend client is what PORT.md says it would need.
#
# What it means. A query is SQL with placeholders $1..$n and its arguments,
# each a text or NULL; a script is queries run one after another by one
# psql, in one transaction when it says so (psql's --single-transaction: a
# failure anywhere rolls all of it back). What a script answers is the text
# its queries printed (psql's unaligned, tuples-only output), which the
# queries here make one JSON value, read back with bend-json.
#
# The arguments never enter the SQL's text: each is a psql variable
# (`-v vK=text`) and the SQL names it `:'vK'`, which psql writes as a
# quoted literal (PQescapeLiteral); a NULL is the word NULL. So a value
# cannot be read as SQL (law `subst_plain`: SQL with no placeholders is
# left as it is).
#
# The connection: DATABASE_URL, given to psql as its -d; a password in it is
# not put on psql's command line (where other users could read it): the
# backend writes it to a passfile at start (Main.bend) and psql gets the URL
# without it.
#
# Every def is prefixed `pg.` (a program's defs share one namespace).

type pg.Q is Data:
  pg.Q{sql: String, args: List<&2, Maybe<&2, String>>}

# psql's program, the URL (without a password)
type pg.Cfg is Data:
  pg.Cfg{psql: String, url: String}

# A choice whose branches are computed only when taken
def pg.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def pg.digit(+c: U32) -> Bool:
  U32.is_ge(c, 48) && U32.is_le(c, 57)

# Placeholders
# ------------

# the n-th argument (from 1): Some text, or None for NULL; past the end NULL
def pg.arg(xs: List<&2, Maybe<&2, String>>, n: Nat) -> Maybe<&2, String>:
  match xs n:
    case Nil{} k:
      None{}
    case Con{x, rest} 0n:
      None{}
    case Con{x, rest} 1n:
      x
    case Con{x, rest} 2n+k:
      pg.arg(rest, 1n+k)

# what $n becomes: the variable of argument n (offset + n), or NULL
def pg.ref(m: Maybe<&2, String>, +k: Nat) -> String:
  match m:
    case None{}:
      "NULL"
    case Some{s}:
      ":'v" ++ Nat.show(k) ++ "'"

# the digits that follow a "$", and what is after them
def pg.num.at(d: Bool, +c: U32, rest: String, +n: Nat, more: Nat -> String & Nat) -> String & Nat:
  match d:
    case True{}:
      more(Nat.add(Nat.mul(n, 10n), U32.to_nat((c - 48 : U32))))
    case False{}:
      (SCon{Chr{c}, rest}, n)

def pg.num(s: String, +n: Nat) -> String & Nat:
  match s:
    case SNil{}:
      ("", n)
    case SCon{Chr{+c}, +rest}:
      pg.num.at(pg.digit(c), c, rest, n, k => pg.num(rest, k))

def pg.dollar(+args: List<&2, Maybe<&2, String>>, +off: Nat, r: String & Nat, more: String -> String) -> String:
  match r:
    case (rest, +n):
      pg.ref(pg.arg(args, n), Nat.add(off, n)) ++ more(rest)

def pg.subst.at(here: Bool, +c: U32, rest: String, +args: List<&2, Maybe<&2, String>>, +off: Nat, more: String -> String) -> String:
  match here:
    case True{}:
      pg.dollar(args, off, pg.num(rest, 0n), more)
    case False{}:
      SCon{Chr{c}, more(rest)}

def pg.starts.digit(s: String) -> Bool:
  match s:
    case SCon{Chr{+c}, r}:
      pg.digit(c)
    case x:
      False{}

# SQL with each $n (followed by a digit) the variable of argument n
# (numbered from off+1 in the script), or NULL. The text after a "$n" is
# substituted as the rest is: fuel is the text's length, which every step
# shortens.
def pg.subst.go(fuel: Nat, s: String, +args: List<&2, Maybe<&2, String>>, +off: Nat) -> String:
  match fuel s:
    case 0n t:
      t
    case 1n+f SNil{}:
      ""
    case 1n+f SCon{Chr{+c}, +rest}:
      pg.subst.at(U32.is_eq(c, 36) && pg.starts.digit(rest), c, rest, args, off, r => pg.subst.go(f, r, args, off))

def pg.subst(+s: String, +args: List<&2, Maybe<&2, String>>, +off: Nat) -> String:
  pg.subst.go(String.length(s), s, args, off)

# A script
# --------

# the -v arguments for a query's arguments (numbered from off+1)
def pg.vars(xs: List<&2, Maybe<&2, String>>, +k: Nat) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{None{}, rest}:
      pg.vars(rest, Nat.add(k, 1n))
    case Con{Some{v}, rest}:
      "-v" <> ("v" ++ Nat.show(Nat.add(k, 1n)) ++ "=" ++ v) <> pg.vars(rest, Nat.add(k, 1n))

type pg.Script is Data:
  pg.Script{text: String, vars: List<&2, String>}

def pg.script.go(qs: List<&2, pg.Q>, +off: Nat, text: String, vars: List<&2, String>) -> pg.Script:
  match qs:
    case Nil{}:
      pg.Script{text, vars}
    case Con{pg.Q{+sql, +args}, rest}:
      pg.script.go(rest, Nat.add(off, List.length(&2, Maybe<&2, String>, args)), text ++ pg.subst(sql, args, off) ++ ";\n",
        List.append(&2, String, vars, pg.vars(args, off)))

# queries as one script, and its variables
def pg.script(qs: List<&2, pg.Q>) -> pg.Script:
  pg.script.go(qs, 0n, "", [])

# What a script answers
# ---------------------

type pg.Out is Data:
  pg.Out{status: U32, out: String, err: String}

def pg.out(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> pg.Out:
  match r:
    case Done{(status, (out, err))}:
      pg.Out{status, out, err}
    case Fail{(code, text)}:
      pg.Out{999, "", text}

# a list of text as Process.run takes it (each used once)
def pg.lin(xs: List<&2, String>) -> List<String>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{x, rest}:
      Con{x, pg.lin(rest)}

def pg.args(+one: Bool, +url: String, vars: List<&2, String>) -> List<&2, String>:
  List.append(&2, String,
    Bool.pick(List<&2, String>, one, ["-X", "-q", "-A", "-t", "-1", "-v", "ON_ERROR_STOP=1", "-d", url],
      ["-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1", "-d", url]), vars)

def pg.cfg.psql(c: pg.Cfg) -> String:
  match c:
    case pg.Cfg{p, u}:
      p

def pg.cfg.url(c: pg.Cfg) -> String:
  match c:
    case pg.Cfg{p, u}:
      u

def pg.exec(+cfg: pg.Cfg, +one: Bool, s: pg.Script) -> IO(pg.Out):
  match s:
    case pg.Script{text, vars}:
      IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, pg.Out,
        Process.run(pg.cfg.psql(cfg), pg.lin(pg.args(one, pg.cfg.url(cfg), vars)), text, 67108864, 30000),
        r => IO.pure(pg.Out, pg.out(r)))

def pg.json.got(m: Maybe<&2, J.js.Json>) -> Result<&2, &2, String, J.js.Json>:
  match m:
    case None{}:
      Fail{"psql printed what is not JSON"}
    case Some{j}:
      Done{j}

def pg.json.blank(empty: Bool, out: String) -> Result<&2, &2, String, J.js.Json>:
  match empty:
    case True{}:
      Done{J.js.Null{}}
    case False{}:
      pg.json.got(J.js.parse(out))

# what psql printed, read as JSON (nothing printed: null)
def pg.json.of(+out: String) -> Result<&2, &2, String, J.js.Json>:
  pg.json.blank(String.is_empty(String.trim(out)), out)

def pg.json.at(ok: Bool, out: String, err: String) -> Result<&2, &2, String, J.js.Json>:
  match ok:
    case True{}:
      pg.json.of(out)
    case False{}:
      Fail{err}

def pg.json(o: pg.Out) -> Result<&2, &2, String, J.js.Json>:
  match o:
    case pg.Out{+st, out, err}:
      pg.json.at(U32.is_eq(st, 0), out, err)

# The queries run, the JSON value they printed read back (Fail: psql's
# complaint, or the value did not read). `one`: all in one transaction.
def pg.run(+cfg: pg.Cfg, +one: Bool, qs: List<&2, pg.Q>) -> IO(Result<&2, &2, String, J.js.Json>):
  IO.bind(pg.Out, Result<&2, &2, String, J.js.Json>, pg.exec(cfg, one, pg.script(qs)),
    o => IO.pure(Result<&2, &2, String, J.js.Json>, pg.json(o)))

# one query
def pg.one(+cfg: pg.Cfg, q: pg.Q) -> IO(Result<&2, &2, String, J.js.Json>):
  pg.run(cfg, False{}, [q])

# Reading rows
# ------------
#
# The queries print their rows as a JSON array of arrays (jsonb_agg of
# jsonb_build_array), so a row's columns are by place.

def pg.rows(j: J.js.Json) -> List<&2, J.js.Json>:
  match j:
    case J.js.Arr{xs}:
      xs
    case x:
      []

def pg.cols(j: J.js.Json) -> List<&2, J.js.Json>:
  match j:
    case J.js.Arr{xs}:
      xs
    case x:
      []

def pg.col(+row: List<&2, J.js.Json>, n: Nat) -> J.js.Json:
  Maybe.default(&2, J.js.Json, List.get(&2, J.js.Json, row, n), J.js.Null{})

def pg.text(j: J.js.Json) -> String:
  match j:
    case J.js.Str{s}:
      s
    case x:
      ""

def pg.mtext(j: J.js.Json) -> Maybe<&2, String>:
  match j:
    case J.js.Str{s}:
      Some{s}
    case x:
      None{}

def pg.nat(j: J.js.Json) -> Nat:
  match j:
    case J.js.Number{n}:
      Maybe.default(&2, Nat, J.js.n.whole(n), 0n)
    case x:
      0n

def pg.mnat(j: J.js.Json) -> Maybe<&2, Nat>:
  match j:
    case J.js.Number{n}:
      J.js.n.whole(n)
    case x:
      None{}

def pg.bool(j: J.js.Json) -> Bool:
  match j:
    case J.js.Bool{b}:
      b
    case x:
      False{}

def pg.some(+s: String) -> Maybe<&2, String>:
  Some{s}

def pg.opt(m: Maybe<&2, Nat>) -> Maybe<&2, String>:
  match m:
    case None{}:
      None{}
    case Some{n}:
      Some{Nat.show(n)}

def pg.btext(b: Bool) -> String:
  match b:
    case True{}:
      "true"
    case False{}:
      "false"

# A time as aeson writes a UTCTime: the queries print
# "YYYY-MM-DDTHH:MM:SS.ffffff" (to_char at UTC), and the fraction's
# trailing zeros go, with its point when it is all zeros; then "Z".
def pg.zeros(s: String) -> String:
  match s:
    case SCon{Chr{+c}, +rest}:
      pg.if(String, U32.is_eq(c, 48), u => pg.zeros(rest), u => SCon{Chr{c}, rest})
    case SNil{}:
      ""

def pg.frac.at(frac: String) -> String:
  match frac:
    case SNil{}:
      ""
    case SCon{c, rest}:
      "." ++ String.reverse(SCon{c, rest})

def pg.time(+s: String) -> String:
  String.take(s, 19n) ++ pg.frac.at(pg.zeros(String.reverse(String.drop(s, 20n)))) ++ "Z"

def pg.mtime(j: J.js.Json) -> Maybe<&2, String>:
  match j:
    case J.js.Str{+s}:
      Some{pg.time(s)}
    case x:
      None{}
