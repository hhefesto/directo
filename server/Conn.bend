import Base
import ../../bend-text/Text.bend as X
import ../../bend-wire/Wire.bend as W

# Conn: DATABASE_URL, and where its password goes.
#
# The Haskell backend hands the URL to libpq (connectPostgreSQL). Here psql
# is run for each query with the URL on its command line, which any user of
# the machine can read (/proc/PID/cmdline); so a password in the URL is
# taken out of it and written to a password file (PGPASSFILE) instead, as
# libpq reads one.
#
# What it means. A URL `scheme://[user[:password]@]host..` is its parts:
# what precedes the user (`scheme://`), the user and password as written
# (percent-encoded), and what follows the "@". `cn.bare(u)` is the URL with
# no password; `cn.line(u)` the passfile's line for it, `*:*:*:user:password`
# (any host, port and database; the user and password percent-decoded, as
# libpq decodes them, and their `:` and `\` escaped with a `\`), or None
# when it has no password. Text that is not such a URL (a conninfo string)
# is left as it is, with no line.
#
# Every def is prefixed `cn.` (a program's defs share one namespace).

type cn.Url is Data:
  cn.Url{pre: String, user: String, pw: Maybe<&2, String>, rest: String}

def cn.cons(+c: U32, t: X.tx.Two) -> X.tx.Two:
  match t:
    case X.tx.Two{a, b}:
      X.tx.Two{SCon{Chr{c}, a}, b}

def cn.cut.at(hit: Bool, +c: U32, +t: String, more: Unit -> X.tx.Two) -> X.tx.Two:
  match hit:
    case True{}:
      X.tx.Two{"", SCon{Chr{c}, t}}
    case False{}:
      cn.cons(c, more(Unit{}))

# the text cut before its first "/" or "?" (the authority, and the rest)
def cn.authority(s: String) -> X.tx.Two:
  match s:
    case SNil{}:
      X.tx.Two{"", ""}
    case SCon{Chr{+c}, +t}:
      cn.cut.at(U32.is_eq(c, 47) || U32.is_eq(c, 63), c, t, u => cn.authority(t))

def cn.rev(t: X.tx.Two) -> X.tx.Two:
  match t:
    case X.tx.Two{a, b}:
      X.tx.Two{String.reverse(a), String.reverse(b)}

def cn.after(+n: Nat, s: String) -> String:
  String.drop(s, n)

def cn.userinfo(+pre: String, ui: X.tx.Two, +rest: String) -> cn.Url:
  match ui:
    case X.tx.Two{u, SNil{}}:
      cn.Url{pre, u, None{}, rest}
    case X.tx.Two{u, SCon{c, p}}:
      cn.Url{pre, u, Some{p}, rest}

# the authority cut at its last "@" (reversed, at the first): the userinfo
# and what follows; none, no userinfo
def cn.at(+pre: String, back: X.tx.Two, +path: String) -> cn.Url:
  match back:
    case X.tx.Two{hp, SNil{}}:
      cn.Url{pre, "", None{}, String.reverse(hp) ++ path}
    case X.tx.Two{hp, SCon{c, ui}}:
      cn.userinfo(pre, X.tx.break.on(":", String.reverse(ui)), String.reverse(hp) ++ path)

def cn.parts(+pre: String, a: X.tx.Two) -> cn.Url:
  match a:
    case X.tx.Two{auth, path}:
      cn.at(pre, X.tx.break.on("@", String.reverse(auth)), path)

def cn.scheme(+u: String, t: X.tx.Two) -> Maybe<&2, cn.Url>:
  match t:
    case X.tx.Two{s, SNil{}}:
      None{}
    case X.tx.Two{+s, r}:
      Some{cn.parts(s ++ "://", cn.authority(String.drop(r, 3n)))}

# A URL's parts (None: not a URL)
def cn.parse(+u: String) -> Maybe<&2, cn.Url>:
  cn.scheme(u, X.tx.break.on("://", u))

def cn.user.at(u: String) -> String:
  match u:
    case SNil{}:
      ""
    case SCon{c, t}:
      SCon{c, t} ++ "@"

# the URL with no password
def cn.unparse(u: cn.Url) -> String:
  match u:
    case cn.Url{pre, user, pw, rest}:
      pre ++ cn.user.at(user) ++ rest

def cn.bare.of(+u: String, m: Maybe<&2, cn.Url>) -> String:
  match m:
    case None{}:
      u
    case Some{x}:
      cn.unparse(x)

# DATABASE_URL without its password
def cn.bare(+u: String) -> String:
  cn.bare.of(u, cn.parse(u))

def cn.hexv(+c: U32) -> Maybe<&2, U32>:
  Bool.pick(Maybe<&2, U32>, U32.is_ge(c, 48) && U32.is_le(c, 57), Some{(c - 48 : U32)},
    Bool.pick(Maybe<&2, U32>, U32.is_ge(c, 97) && U32.is_le(c, 102), Some{(c - 87 : U32)},
      Bool.pick(Maybe<&2, U32>, U32.is_ge(c, 65) && U32.is_le(c, 70), Some{(c - 55 : U32)}, None{})))

# Percent-decoding, a character at a time: plain, just after a "%", or
# after a "%" and one hex digit (a "%" not before two hex digits is itself)
type cn.P is Data:
  cn.N{}
  cn.Pc{}
  cn.Q{c: U32, v: U32}

type cn.Step is Data:
  cn.Step{out: List<&2, U32>, st: cn.P}

def cn.one(+c: U32) -> List<&2, U32>:
  W.wr.utf8.of(SCon{Chr{c}, SNil{}})

def cn.plain(+c: U32) -> cn.Step:
  Bool.pick(cn.Step, U32.is_eq(c, 37), cn.Step{[], cn.Pc{}}, cn.Step{cn.one(c), cn.N{}})

def cn.before(pre: List<&2, U32>, s: cn.Step) -> cn.Step:
  match s:
    case cn.Step{o, st}:
      cn.Step{List.append(&2, U32, pre, o), st}

def cn.first(m: Maybe<&2, U32>, +c: U32) -> cn.Step:
  match m:
    case Some{v}:
      cn.Step{[], cn.Q{c, v}}
    case None{}:
      cn.before([37], cn.plain(c))

def cn.second(m: Maybe<&2, U32>, +c1: U32, +v1: U32, +c: U32) -> cn.Step:
  match m:
    case Some{v}:
      cn.Step{[((v1 * 16) + v : U32)], cn.N{}}
    case None{}:
      cn.before(37 <> cn.one(c1), cn.plain(c))

def cn.step(st: cn.P, +c: U32) -> cn.Step:
  match st:
    case cn.N{}:
      cn.plain(c)
    case cn.Pc{}:
      cn.first(cn.hexv(c), c)
    case cn.Q{+c1, +v1}:
      cn.second(cn.hexv(c), c1, v1, c)

def cn.fin(st: cn.P) -> List<&2, U32>:
  match st:
    case cn.N{}:
      []
    case cn.Pc{}:
      [37]
    case cn.Q{c1, v1}:
      37 <> cn.one(c1)

def cn.pct.with(r: cn.Step, more: cn.P -> List<&2, U32>) -> List<&2, U32>:
  match r:
    case cn.Step{o, st}:
      List.append(&2, U32, o, more(st))

# percent-decoding, to bytes
def cn.pct.go(s: String, st: cn.P) -> List<&2, U32>:
  match s:
    case SNil{}:
      cn.fin(st)
    case SCon{Chr{+c}, t}:
      cn.pct.with(cn.step(st, c), y => cn.pct.go(t, y))

def cn.dec(s: String) -> String:
  W.wr.utf8(cn.pct.go(s, cn.N{}))

# a passfile field: `:` and `\` escaped with a `\`
def cn.esc(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      Bool.pick(String, U32.is_eq(c, 58) || U32.is_eq(c, 92), SCon{Chr{92}, SCon{Chr{c}, SNil{}}}, SCon{Chr{c}, SNil{}}) ++ cn.esc(t)

# a passfile field, "*" (any) when empty
def cn.field(s: String) -> String:
  match s:
    case SNil{}:
      "*"
    case SCon{c, t}:
      SCon{c, t}

def cn.line.of(m: Maybe<&2, cn.Url>) -> Maybe<&2, String>:
  match m:
    case Some{cn.Url{pre, user, Some{pw}, rest}}:
      Some{"*:*:*:" ++ cn.field(cn.esc(cn.dec(user))) ++ ":" ++ cn.esc(cn.dec(pw)) ++ "\n"}
    case x:
      None{}

# the passfile's line for DATABASE_URL (None: it has no password)
def cn.line(+u: String) -> Maybe<&2, String>:
  cn.line.of(cn.parse(u))
