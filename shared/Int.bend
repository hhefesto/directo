import Base
import ../../bend-json/Json.bend as J

# Int: a 64-bit integer as the Haskell backend has one (Int and Int64, both
# 64 bits there: ids, quantities, prices), held as its decimal digits.
#
# Why digits: Bend's Nat is, at run time, a lane's immediate, at most
# 2^48-1 (past that the program stops: "a Nat past the largest immediate"),
# and a request may carry any value servant and aeson read as an Int, up to
# 2^63-1. Reading such a value into a Nat would let one request stop the
# backend. So an Int is its sign and digits, compared and checked as text;
# it becomes a Nat (`in.nat`) only when it is a natural number below 10^14.
#
# What it means: `in.I{neg, ds}` is the integer (-1)^neg * ds, ds read in
# decimal. It is kept in one form (`in.mk`): ds without leading zeros ("0"
# for zero) and no negative zero, within Int64's bounds [-2^63, 2^63-1].
#
# Every def is prefixed `in.` (a program's defs share one namespace).

type in.I is Data:
  in.I{neg: Bool, ds: String}

# A choice whose branches are computed only when taken
def in.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def in.digit(+c: U32) -> Bool:
  U32.is_ge(c, 48) && U32.is_le(c, 57)

# Digits
# ------

def in.trim.at(zero: Bool, +c: U32, t: String, more: Unit -> String) -> String:
  match zero:
    case True{}:
      more(Unit{})
    case False{}:
      SCon{Chr{c}, t}

# digits without their leading zeros ("0" when nothing is left)
def in.trim(s: String) -> String:
  match s:
    case SNil{}:
      "0"
    case SCon{Chr{+c}, +t}:
      in.trim.at(U32.is_eq(c, 48), c, t, u => in.trim(t))

def in.span.cons(+c: U32, r: String & String) -> String & String:
  match r:
    case (ds, rest):
      (SCon{Chr{c}, ds}, rest)

def in.span.at(d: Bool, +c: U32, t: String, more: Unit -> String & String) -> String & String:
  match d:
    case True{}:
      in.span.cons(c, more(Unit{}))
    case False{}:
      ("", SCon{Chr{c}, t})

# the digits text starts with, and what follows them
def in.span(s: String) -> String & String:
  match s:
    case SNil{}:
      ("", "")
    case SCon{Chr{+c}, +t}:
      in.span.at(in.digit(c), c, t, u => in.span(t))

# 2^63 - 1 and 2^63
def in.max() -> String:
  "9223372036854775807"

def in.min.abs() -> String:
  "9223372036854775808"

# digits (no leading zeros) at most the bound's, compared as numbers: the
# shorter is smaller; of the same length, as text
def in.le(+ds: String, +bound: String) -> Bool:
  Nat.is_lt(String.length(ds), String.length(bound))
    || (Nat.is_eq(String.length(ds), String.length(bound)) && String.is_le(ds, bound))

# whether (-1)^neg * ds is within Int64's bounds (ds without leading zeros)
def in.fits(neg: Bool, +ds: String) -> Bool:
  match neg:
    case True{}:
      in.le(ds, in.min.abs())
    case False{}:
      in.le(ds, in.max())

# The one form
# ------------

def in.mk.at(neg: Bool, +ds: String) -> in.I:
  in.I{neg && Bool.not(String.eq(ds, "0")), ds}

# (-1)^neg * ds in its one form
def in.mk(neg: Bool, ds: String) -> in.I:
  in.mk.at(neg, in.trim(ds))

def in.zero() -> in.I:
  in.I{False{}, "0"}

def in.of.nat(n: Nat) -> in.I:
  in.I{False{}, Nat.show(n)}

# its decimal text, as Haskell's show writes an Int
def in.show(i: in.I) -> String:
  match i:
    case in.I{True{}, ds}:
      "-" ++ ds
    case in.I{False{}, ds}:
      ds

def in.eq(a: in.I, b: in.I) -> Bool:
  String.eq(in.show(a), in.show(b))

# Below 10^14 (14 digits at most), a natural number is a Nat Bend holds.
def in.small(+ds: String) -> Bool:
  Nat.is_le(String.length(ds), 14n)

def in.nat.at(ok: Bool, +ds: String) -> Maybe<&2, Nat>:
  match ok:
    case True{}:
      Nat.read(ds)
    case False{}:
      None{}

# its value as a Nat: when it is a natural number below 10^14
def in.nat(i: in.I) -> Maybe<&2, Nat>:
  match i:
    case in.I{True{}, ds}:
      None{}
    case in.I{False{}, +ds}:
      in.nat.at(in.small(ds), ds)

def in.positive(i: in.I) -> Bool:
  match i:
    case in.I{True{}, ds}:
      False{}
    case in.I{False{}, ds}:
      Bool.not(String.eq(ds, "0"))

def in.le.nat.at(m: Maybe<&2, Nat>, +n: Nat) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{v}:
      Nat.is_le(v, n)

# i <= n (Haskell's `i <= fromIntegral n`): a negative i is; a natural
# number is when it is small and no more than n (n, a Nat, is small)
def in.le.nat(i: in.I, +n: Nat) -> Bool:
  match i:
    case in.I{True{}, ds}:
      True{}
    case in.I{False{}, +ds}:
      in.le.nat.at(in.nat.at(in.small(ds), ds), n)

# its digits as JSON's (a number written as Haskell's show writes an Int)
def in.json.got(neg: Bool, m: Maybe<&2, List<&2, J.js.D>>) -> J.js.Json:
  match m:
    case Some{Con{d, ds}}:
      J.js.Number{J.js.N{neg, d, ds, [], J.js.ENone{}}}
    case x:
      J.js.Number{J.js.N{False{}, J.js.D0{}, [], [], J.js.ENone{}}}

def in.json(i: in.I) -> J.js.Json:
  match i:
    case in.I{neg, ds}:
      in.json.got(neg, J.js.ds.of(ds))

# Read from a URL's path (http-api-data's Int: parseBounded (signed decimal))
# ------------------------------------------------------------------------

def in.unparsed(+s: String, more: String) -> String:
  "could not parse: `" ++ s ++ "'" ++ more

def in.bounded.at(ok: Bool, +s: String, neg: Bool, +ds: String) -> Result<&2, &2, String, in.I>:
  match ok:
    case True{}:
      Done{in.mk.at(neg, ds)}
    case False{}:
      Fail{"out of bounds: `" ++ s ++ "' (should be between -9223372036854775808 and 9223372036854775807)"}

def in.bounded(+s: String, +neg: Bool, +ds: String) -> Result<&2, &2, String, in.I>:
  in.bounded.at(in.fits(neg, ds), s, neg, ds)

def in.read.end(+s: String, neg: Bool, sp: String & String) -> Result<&2, &2, String, in.I>:
  match sp:
    case (SNil{}, r):
      Fail{in.unparsed(s, " (input does not start with a digit)")}
    case (+ds, SNil{}):
      in.bounded(s, neg, in.trim(ds))
    case (ds, r):
      Fail{in.unparsed(s, "")}

def in.read.at(minus: Bool, plus: Bool, +s: String, t: String) -> Result<&2, &2, String, in.I>:
  match minus plus:
    case True{} _:
      in.read.end(s, True{}, in.span(t))
    case False{} True{}:
      in.read.end(s, False{}, in.span(t))
    case False{} False{}:
      in.read.end(s, False{}, in.span(s))

# A path piece read as servant reads an Int capture: an optional "-" or
# "+", decimal digits, nothing after them, within Int64's bounds; else why
# not, in http-api-data's words
def in.read(+s: String) -> Result<&2, &2, String, in.I>:
  match s:
    case SNil{}:
      Fail{in.unparsed("", " (input does not start with a digit)")}
    case SCon{Chr{+c}, +t}:
      in.read.at(U32.is_eq(c, 45), U32.is_eq(c, 43), SCon{Chr{c}, t}, t)
