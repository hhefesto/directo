import Base
import ../../bend-json/Json.bend as J
import ../shared/Int.bend as I

# Aeson: a request's body read as the Haskell backend reads it, and, when it
# does not read, aeson's own words for why (servant answers 400 with them).
# Servant's JSON body is aeson's eitherDecode, then the body type's FromJSON
# instance, which GHC.Generics derives with aeson's defaultOptions; this is
# both, on the body's bytes.
#
# What it means. For a decoder dec (a partial function from JSON values to
# X that, where it is undefined, says where in the value and why) and a
# body's bytes, `ae.decode(dec, bytes)` is
#
#   Fail{m}                  when the bytes are not JSON: m is what aeson's
#                            tokenizer says at the first thing it cannot read
#   Fail{"Error in $P: m"}   when they are, but dec refuses the value: P is
#                            where (".key", "[i]"), m why
#   Fail{"Trailing garbage"} when dec reads the value but more than spaces
#                            follow it
#   Done{x}                  else, x what dec reads
#
# The decoders are aeson's: a field of an object (missing: "key ... not
# found", unless it may be omitted, as a Maybe field may), a list (each
# element at its index), a Maybe (null is None), Text, Bool, and the bounded
# integers Int and Int64 (a number that is a whole number within 64 bits,
# kept as Int.bend's digits, since a Nat past 2^48-1 stops a Bend program).
#
# Where it differs from aeson: an exponent of ten digits or more is taken
# as 10^9 (aeson reads it into an Int, which wraps); the decisions (whole?
# within 64 bits?) are the same, the number shown in a message is not.
#
# Every def is prefixed `ae.` (a program's defs share one namespace).

# A choice whose branches are computed only when taken
def ae.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def ae.digit(+c: U32) -> Bool:
  U32.is_ge(c, 48) && U32.is_le(c, 57)

# Haskell's show of a string
# --------------------------
#
# What aeson's messages quote is shown as Haskell's `show` shows a String:
# in double quotes, `"` and `\` escaped, a code point past 127 as `\` and its
# decimal (then `\&` when a digit follows), DEL as `\DEL`, the control
# characters by their names (`\n`, `\NUL`, `\ESC`, ...).

def ae.amp(b: Bool) -> String:
  match b:
    case True{}:
      "\\&"
    case False{}:
      ""

# the names Haskell shows the control characters by (asciiTab)
def ae.ctrl.names() -> List<&2, String>:
  ["NUL", "SOH", "STX", "ETX", "EOT", "ENQ", "ACK", "BEL", "BS", "HT", "LF", "VT", "FF", "CR", "SO", "SI",
   "DLE", "DC1", "DC2", "DC3", "DC4", "NAK", "SYN", "ETB", "CAN", "EM", "SUB", "ESC", "FS", "GS", "RS", "US"]

def ae.ctrl.name(+c: U32) -> String:
  "\\" ++ Maybe.default(&2, String, List.get(&2, String, ae.ctrl.names(), U32.to_nat(c)), "")

# a control character (below a space); nh: the next is 'H' (so "\SO" is
# followed by "\&")
def ae.ctrl(+c: U32, nh: Bool) -> String:
  ae.if(String, U32.is_eq(c, 7), u => "\\a",
  u => ae.if(String, U32.is_eq(c, 8), v => "\\b",
  v => ae.if(String, U32.is_eq(c, 12), w => "\\f",
  w => ae.if(String, U32.is_eq(c, 10), x => "\\n",
  x => ae.if(String, U32.is_eq(c, 13), y => "\\r",
  y => ae.if(String, U32.is_eq(c, 9), z => "\\t",
  z => ae.if(String, U32.is_eq(c, 11), a => "\\v",
  a => ae.if(String, U32.is_eq(c, 14), b => "\\SO" ++ ae.amp(nh), b => ae.ctrl.name(c)))))))))

# one character of a string as show writes it (showLitString); nd, nh:
# whether the next one is a digit, or 'H'
def ae.lit.one(+c: U32, nd: Bool, nh: Bool) -> String:
  ae.if(String, U32.is_eq(c, 34), u => "\\\"",
  u => ae.if(String, U32.is_gt(c, 127), v => "\\" ++ U32.show(c) ++ ae.amp(nd),
  v => ae.if(String, U32.is_eq(c, 127), w => "\\DEL",
  w => ae.if(String, U32.is_eq(c, 92), x => "\\\\",
  x => ae.if(String, U32.is_ge(c, 32), y => SCon{Chr{c}, SNil{}}, y => ae.ctrl(c, nh))))))

def ae.next.digit(cs: List<&2, U32>) -> Bool:
  match cs:
    case Nil{}:
      False{}
    case Con{+c, t}:
      ae.digit(c)

def ae.next.h(cs: List<&2, U32>) -> Bool:
  match cs:
    case Nil{}:
      False{}
    case Con{c, t}:
      U32.is_eq(c, 72)

def ae.lit(cs: List<&2, U32>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{+c, +rest}:
      ae.lit.one(c, ae.next.digit(rest), ae.next.h(rest)) ++ ae.lit(rest)

# characters (code points, or a ByteString's bytes) as show writes a String
def ae.show(cs: List<&2, U32>) -> String:
  "\"" ++ ae.lit(cs) ++ "\""

def ae.codes(s: String) -> List<&2, U32>:
  match s:
    case SNil{}:
      []
    case SCon{Chr{c}, t}:
      c <> ae.codes(t)

def ae.show.s(s: String) -> String:
  ae.show(ae.codes(s))

# a character as show writes a Char
def ae.show.c(+c: U32) -> String:
  "'" ++ ae.if(String, U32.is_eq(c, 39), u => "\\'", u => ae.if(String, U32.is_eq(c, 34), v => "\"", v => ae.lit.one(c, False{}, False{}))) ++ "'"

# The tokenizer (Data.Aeson.Decoding.ByteString.Lazy)
# ---------------------------------------------------
#
# A value read from bytes, and the bytes after it; or what aeson says where
# it stops. One def reads every kind of value (Bend has no mutual
# recursion): `ae.go(fuel, mode, bytes)`, the mode saying what is being
# read (a value; an array or an object, after its opening or after an
# element). Each call reads at least one byte before calling again, so the
# input's length is fuel enough.

type ae.Tk is Data:
  ae.Tk{v: J.js.Json, rest: List<&2, U32>}

type ae.Mode is Data:
  ae.MVal{}
  ae.MArr{}
  ae.MArr1{acc: List<&2, J.js.Json>}
  ae.MObj{}
  ae.MObj1{ks: List<&2, String>, vs: List<&2, J.js.Json>}

# what a value starts with
type ae.Kind is Data:
  ae.KObj{}
  ae.KArr{}
  ae.KStr{}
  ae.KMinus{}
  ae.KDigit{}
  ae.KN{}
  ae.KT{}
  ae.KF{}
  ae.KOther{}

def ae.kind(+w: U32) -> ae.Kind:
  ae.if(ae.Kind, U32.is_eq(w, 123), u => ae.KObj{},
  u => ae.if(ae.Kind, U32.is_eq(w, 91), v => ae.KArr{},
  v => ae.if(ae.Kind, U32.is_eq(w, 34), x => ae.KStr{},
  x => ae.if(ae.Kind, U32.is_eq(w, 45), y => ae.KMinus{},
  y => ae.if(ae.Kind, ae.digit(w), z => ae.KDigit{},
  z => ae.if(ae.Kind, U32.is_eq(w, 110), a => ae.KN{},
  a => ae.if(ae.Kind, U32.is_eq(w, 116), b => ae.KT{},
  b => ae.if(ae.Kind, U32.is_eq(w, 102), c => ae.KF{}, c => ae.KOther{}))))))))

# punctuation between values
type ae.Pun is Data:
  ae.PComma{}
  ae.PColon{}
  ae.PQuote{}
  ae.PEndA{}
  ae.PEndO{}
  ae.POther{}

def ae.pun(+w: U32) -> ae.Pun:
  ae.if(ae.Pun, U32.is_eq(w, 44), u => ae.PComma{},
  u => ae.if(ae.Pun, U32.is_eq(w, 58), v => ae.PColon{},
  v => ae.if(ae.Pun, U32.is_eq(w, 34), x => ae.PQuote{},
  x => ae.if(ae.Pun, U32.is_eq(w, 93), y => ae.PEndA{},
  y => ae.if(ae.Pun, U32.is_eq(w, 125), z => ae.PEndO{}, z => ae.POther{})))))

def ae.space(+b: U32) -> Bool:
  U32.is_eq(b, 32) || U32.is_eq(b, 10) || U32.is_eq(b, 13) || U32.is_eq(b, 9)

def ae.skip.at(sp: Bool, +b: U32, t: List<&2, U32>, more: Unit -> List<&2, U32>) -> List<&2, U32>:
  match sp:
    case True{}:
      more(Unit{})
    case False{}:
      Con{b, t}

# the bytes after the spaces they start with (skipSpace)
def ae.skip(bs: List<&2, U32>) -> List<&2, U32>:
  match bs:
    case Nil{}:
      []
    case Con{+b, +t}:
      ae.skip.at(ae.space(b), b, t, u => ae.skip(t))

# only spaces (lbsSpace)
def ae.spaces(bs: List<&2, U32>) -> Bool:
  match bs:
    case Nil{}:
      True{}
    case Con{+b, t}:
      ae.space(b) && ae.spaces(t)

# what aeson quotes of where it stopped: the next 30 bytes, shown
def ae.begin(+bs: List<&2, U32>) -> String:
  ae.show(List.take(&2, U32, bs, 30n))

def ae.unexpected(+bs: List<&2, U32>, +want: String) -> String:
  "Unexpected " ++ ae.begin(bs) ++ ", expecting " ++ want

def ae.eof(+want: String) -> String:
  "Unexpected end-of-input, expecting " ++ want

# Strings
# -------
#
# A literal's bytes up to its closing quote (scanStringLiteral): a control
# byte in it is refused, a backslash takes the next byte with it; with no
# backslash and no byte past 127 the bytes are its text, else they are
# unescaped (unescapeText: UTF-8 checked, escapes read).

type ae.Lit is Data:
  ae.Lit{acc: List<&2, U32>, esc: Bool, rest: List<&2, U32>}

# a byte in a literal
type ae.SC is Data:
  ae.SQuote{}
  ae.SSlash{}
  ae.SCtl{}
  ae.SHigh{}
  ae.SPlain{}

def ae.sc(+b: U32) -> ae.SC:
  ae.if(ae.SC, U32.is_eq(b, 34), u => ae.SQuote{},
  u => ae.if(ae.SC, U32.is_eq(b, 92), v => ae.SSlash{},
  v => ae.if(ae.SC, U32.is_lt(b, 32), x => ae.SCtl{},
  x => ae.if(ae.SC, U32.is_gt(b, 127), y => ae.SHigh{}, y => ae.SPlain{}))))

def ae.scan.at(slash: Bool, k: ae.SC, +b: U32, t: List<&2, U32>, acc: List<&2, U32>, esc: Bool,
    more: List<&2, U32> -> Bool -> Bool -> Result<&2, &2, String, ae.Lit>) -> Result<&2, &2, String, ae.Lit>:
  match slash k:
    case True{} x:
      more(b <> acc, True{}, False{})
    case False{} ae.SQuote{}:
      Done{ae.Lit{acc, esc, t}}
    case False{} ae.SSlash{}:
      more(b <> acc, True{}, True{})
    case False{} ae.SCtl{}:
      Fail{"Unespected control character while parsing string literal"}
    case False{} ae.SHigh{}:
      more(b <> acc, True{}, False{})
    case False{} ae.SPlain{}:
      more(b <> acc, esc, False{})

# acc: the literal's bytes so far, last first; slash: the last was a
# backslash
def ae.scan(bs: List<&2, U32>, acc: List<&2, U32>, esc: Bool, slash: Bool) -> Result<&2, &2, String, ae.Lit>:
  match bs:
    case Nil{}:
      Fail{"Unexpected end-of-input while parsing string literal"}
    case Con{+b, +t}:
      ae.scan.at(slash, ae.sc(b), b, t, acc, esc, a => e => s => ae.scan(t, a, e, s))

# unescapeText, a machine over the bytes: its states
type ae.U is Data:
  ae.U0{}
  ae.U2{b1: U32}
  ae.U3{b1: U32}
  ae.U3b{b1: U32, b2: U32}
  ae.U4{b1: U32}
  ae.U4b{b1: U32, b2: U32}
  ae.U4c{b1: U32, b2: U32, b3: U32}
  ae.UE{}
  ae.UX{n: Nat, acc: U32, hi: U32, low: Bool}
  ae.US{hi: U32}
  ae.UU{hi: U32}
  ae.UBad{}

# a step: the next state, and the code point it writes, if any
type ae.Step is Data:
  ae.Step{st: ae.U, put: Maybe<&2, U32>}

def ae.to(st: ae.U) -> ae.Step:
  ae.Step{st, None{}}

def ae.put(+c: U32) -> ae.Step:
  ae.Step{ae.U0{}, Some{c}}

def ae.stop() -> ae.Step:
  ae.Step{ae.UBad{}, None{}}

def ae.cont(+b: U32) -> Bool:
  U32.is_eq(U32.and(b, 192), 128)

def ae.ok(ok: Bool, +c: U32) -> ae.Step:
  match ok:
    case True{}:
      ae.put(c)
    case False{}:
      ae.stop()

def ae.u.start(+b: U32) -> ae.Step:
  ae.if(ae.Step, U32.is_eq(b, 92), u => ae.to(ae.UE{}),
  u => ae.if(ae.Step, U32.is_lt(b, 128), v => ae.put(b),
  v => ae.if(ae.Step, U32.is_lt(b, 192), w => ae.stop(),
  w => ae.if(ae.Step, U32.is_lt(b, 224), x => ae.to(ae.U2{b}),
  x => ae.if(ae.Step, U32.is_lt(b, 240), y => ae.to(ae.U3{b}),
  y => ae.if(ae.Step, U32.is_lt(b, 248), z => ae.to(ae.U4{b}), z => ae.stop()))))))

def ae.low6(+b: U32) -> U32:
  U32.and(b, 63)

def ae.u.two.at(ok: Bool, +c: U32) -> ae.Step:
  ae.ok(ok && U32.is_ge(c, 128), c)

def ae.u.two(+b1: U32, +b: U32) -> ae.Step:
  ae.u.two.at(ae.cont(b), U32.add(U32.mul(ae.low6(b1), 64), ae.low6(b)))

def ae.u.three.at(ok: Bool, +c: U32) -> ae.Step:
  ae.ok(ok && ((U32.is_ge(c, 2048) && U32.is_lt(c, 55296)) || U32.is_gt(c, 57343)), c)

def ae.u.three(+b1: U32, +b2: U32, +b: U32) -> ae.Step:
  ae.u.three.at(ae.cont(b), U32.add(U32.add(U32.mul(U32.and(b1, 15), 4096), U32.mul(ae.low6(b2), 64)), ae.low6(b)))

def ae.u.four.at(ok: Bool, +c: U32) -> ae.Step:
  ae.ok(ok && U32.is_ge(c, 65536) && U32.is_lt(c, 1114112), c)

def ae.u.four(+b1: U32, +b2: U32, +b3: U32, +b: U32) -> ae.Step:
  ae.u.four.at(ae.cont(b), U32.add(U32.add(U32.mul(U32.and(b1, 7), 262144), U32.mul(ae.low6(b2), 4096)),
    U32.add(U32.mul(ae.low6(b3), 64), ae.low6(b))))

def ae.u.more(ok: Bool, st: ae.U) -> ae.Step:
  match ok:
    case True{}:
      ae.to(st)
    case False{}:
      ae.stop()

# after a backslash
def ae.u.esc(+b: U32) -> ae.Step:
  ae.if(ae.Step, U32.is_eq(b, 34) || U32.is_eq(b, 92) || U32.is_eq(b, 47), u => ae.put(b),
  u => ae.if(ae.Step, U32.is_eq(b, 98), v => ae.put(8),
  v => ae.if(ae.Step, U32.is_eq(b, 102), w => ae.put(12),
  w => ae.if(ae.Step, U32.is_eq(b, 110), x => ae.put(10),
  x => ae.if(ae.Step, U32.is_eq(b, 114), y => ae.put(13),
  y => ae.if(ae.Step, U32.is_eq(b, 116), z => ae.put(9),
  z => ae.u.more(U32.is_eq(b, 117), ae.UX{4n, 0, 0, False{}})))))))

def ae.hexv(+b: U32) -> Maybe<&2, U32>:
  ae.if(Maybe<&2, U32>, ae.digit(b), u => Some{(b - 48 : U32)},
  u => ae.if(Maybe<&2, U32>, U32.is_ge(b, 65) && U32.is_le(b, 70), v => Some{(b - 55 : U32)},
  v => ae.if(Maybe<&2, U32>, U32.is_ge(b, 97) && U32.is_le(b, 102), w => Some{(b - 87 : U32)}, w => None{})))

# the last of four hex digits: a code point, or the first half of a
# surrogate pair (then "\u" and the second), or the second half
def ae.u.fin(+a: U32, +hi: U32, low: Bool) -> ae.Step:
  match low:
    case False{}:
      ae.if(ae.Step, U32.is_lt(a, 55296) || U32.is_gt(a, 57343), u => ae.put(a),
        u => ae.u.more(U32.is_lt(a, 56320), ae.US{a}))
    case True{}:
      ae.ok(U32.is_ge(a, 56320) && U32.is_le(a, 57343), U32.add(65536, U32.add(U32.mul((hi - 55296 : U32), 1024), (a - 56320 : U32))))

def ae.u.hex.got(+n: Nat, +a: U32, +hi: U32, +low: Bool) -> ae.Step:
  match n:
    case 0n:
      ae.stop()
    case 1n+k:
      ae.if(ae.Step, Nat.is_eq(k, 0n), u => ae.u.fin(a, hi, low), u => ae.to(ae.UX{k, a, hi, low}))

def ae.u.hex(+n: Nat, +acc: U32, +hi: U32, +low: Bool, m: Maybe<&2, U32>) -> ae.Step:
  match m:
    case None{}:
      ae.stop()
    case Some{+v}:
      ae.u.hex.got(n, U32.add(U32.mul(acc, 16), v), hi, low)

def ae.u.step(st: ae.U, +b: U32) -> ae.Step:
  match st:
    case ae.U0{}:
      ae.u.start(b)
    case ae.U2{+b1}:
      ae.u.two(b1, b)
    case ae.U3{+b1}:
      ae.u.more(ae.cont(b), ae.U3b{b1, b})
    case ae.U3b{+b1, +b2}:
      ae.u.three(b1, b2, b)
    case ae.U4{+b1}:
      ae.u.more(ae.cont(b), ae.U4b{b1, b})
    case ae.U4b{+b1, +b2}:
      ae.u.more(ae.cont(b), ae.U4c{b1, b2, b})
    case ae.U4c{+b1, +b2, +b3}:
      ae.u.four(b1, b2, b3, b)
    case ae.UE{}:
      ae.u.esc(b)
    case ae.UX{+n, +acc, +hi, +low}:
      ae.u.hex(n, acc, hi, low, ae.hexv(b))
    case ae.US{+hi}:
      ae.u.more(U32.is_eq(b, 92), ae.UU{hi})
    case ae.UU{+hi}:
      ae.u.more(U32.is_eq(b, 117), ae.UX{4n, 0, hi, True{}})
    case ae.UBad{}:
      ae.stop()

type ae.Uo is Data:
  ae.Uo{st: ae.U, out: List<&2, U32>}

def ae.u.push(m: Maybe<&2, U32>, out: List<&2, U32>) -> List<&2, U32>:
  match m:
    case None{}:
      out
    case Some{c}:
      c <> out

def ae.u.then(s: ae.Step, out: List<&2, U32>, k: ae.U -> List<&2, U32> -> ae.Uo) -> ae.Uo:
  match s:
    case ae.Step{st, m}:
      k(st, ae.u.push(m, out))

# out: the code points written, last first
def ae.u.run(bs: List<&2, U32>, st: ae.U, out: List<&2, U32>) -> ae.Uo:
  match bs:
    case Nil{}:
      ae.Uo{st, out}
    case Con{+b, t}:
      ae.u.then(ae.u.step(st, b), out, s => o => ae.u.run(t, s, o))

# code points, last first, as text
def ae.text.of(cs: List<&2, U32>, acc: String) -> String:
  match cs:
    case Nil{}:
      acc
    case Con{c, t}:
      ae.text.of(t, SCon{Chr{c}, acc})

def ae.u.end(u: ae.Uo) -> Result<&2, &2, String, String>:
  match u:
    case ae.Uo{ae.U0{}, out}:
      Done{ae.text.of(out, "")}
    case ae.Uo{s, out}:
      Fail{"Cannot decode input: Data.Text.Internal.Encoding.decodeUtf8: Invalid UTF-8 stream"}

# a literal's bytes (between its quotes) as text (unescapeText)
def ae.unescape(bs: List<&2, U32>) -> Result<&2, &2, String, String>:
  ae.u.end(ae.u.run(bs, ae.U0{}, []))

type ae.Got is Data:
  ae.Got{s: String, rest: List<&2, U32>}

def ae.lit.got(r: Result<&2, &2, String, String>, rest: List<&2, U32>) -> Result<&2, &2, String, ae.Got>:
  match r:
    case Fail{m}:
      Fail{m}
    case Done{s}:
      Done{ae.Got{s, rest}}

def ae.lit.read(l: ae.Lit) -> Result<&2, &2, String, ae.Got>:
  match l:
    case ae.Lit{acc, True{}, rest}:
      ae.lit.got(ae.unescape(List.reverse(&2, U32, acc)), rest)
    case ae.Lit{acc, False{}, rest}:
      Done{ae.Got{ae.text.of(acc, ""), rest}}

def ae.string.got(r: Result<&2, &2, String, ae.Lit>) -> Result<&2, &2, String, ae.Got>:
  match r:
    case Fail{m}:
      Fail{m}
    case Done{l}:
      ae.lit.read(l)

# a string literal's text and what follows it (bs: after its opening quote)
def ae.string(bs: List<&2, U32>) -> Result<&2, &2, String, ae.Got>:
  ae.string.got(ae.scan(bs, [], False{}, False{}))

# Numbers
# -------
#
# scanNumberLiteral: digits (no leading zero), then a fraction, then an
# exponent; the number is kept as written (its digits).

type ae.Span is Data:
  ae.Span{ds: List<&2, J.js.D>, rest: List<&2, U32>}

def ae.span.cons(d: J.js.D, s: ae.Span) -> ae.Span:
  match s:
    case ae.Span{ds, r}:
      ae.Span{d <> ds, r}

def ae.span.at(m: Maybe<&2, J.js.D>, +b: U32, t: List<&2, U32>, more: Unit -> ae.Span) -> ae.Span:
  match m:
    case Some{d}:
      ae.span.cons(d, more(Unit{}))
    case None{}:
      ae.Span{[], Con{b, t}}

# the digits bs starts with, and the bytes after them
def ae.span(bs: List<&2, U32>) -> ae.Span:
  match bs:
    case Nil{}:
      ae.Span{[], []}
    case Con{+b, +t}:
      ae.span.at(J.js.d.of(b), b, t, u => ae.span(t))

def ae.n.end() -> String:
  "Unexpected end-of-input while parsing number literal"

def ae.n.byte(+w: U32) -> String:
  "Unexpected " ++ U32.show(w) ++ " while parsing number literal"

def ae.n.char(+w: U32) -> String:
  "Unexpected " ++ ae.show.c(w) ++ " while parsing number literal"

def ae.n.tk(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>, e: J.js.Exp, rest: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  Done{ae.Tk{J.js.Number{J.js.N{neg, d, ds, fs, e}}, rest}}

def ae.n.e.of(eneg: Bool, s: ae.Span, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match s:
    case ae.Span{Con{e1, es}, r}:
      ae.n.tk(neg, d, ds, fs, J.js.ESome{eneg, e1, es}, r)
    case ae.Span{Nil{}, r}:
      ae.n.tk(neg, d, ds, fs, J.js.ENone{}, r)

def ae.n.esign.at(dig: Bool, +w: U32, t: List<&2, U32>, eneg: Bool, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match dig:
    case True{}:
      ae.n.e.of(eneg, ae.span(Con{w, t}), neg, d, ds, fs)
    case False{}:
      Fail{ae.n.char(w)}

# after an exponent's sign
def ae.n.esign(eneg: Bool, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.n.end()}
    case Con{+w, t}:
      ae.n.esign.at(ae.digit(w), w, t, eneg, neg, d, ds, fs)

type ae.EC is Data:
  ae.EDigit{}
  ae.EPlus{}
  ae.EMinus{}
  ae.EOther{}

def ae.ec(+w: U32) -> ae.EC:
  ae.if(ae.EC, ae.digit(w), u => ae.EDigit{},
  u => ae.if(ae.EC, U32.is_eq(w, 43), v => ae.EPlus{},
  v => ae.if(ae.EC, U32.is_eq(w, 45), x => ae.EMinus{}, x => ae.EOther{})))

def ae.n.exp.at(k: ae.EC, +w: U32, t: List<&2, U32>, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match k:
    case ae.EDigit{}:
      ae.n.e.of(False{}, ae.span(Con{w, t}), neg, d, ds, fs)
    case ae.EPlus{}:
      ae.n.esign(False{}, neg, d, ds, fs, t)
    case ae.EMinus{}:
      ae.n.esign(True{}, neg, d, ds, fs, t)
    case ae.EOther{}:
      Fail{ae.n.char(w)}

# after "e" or "E"
def ae.n.exp(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.n.end()}
    case Con{+w, t}:
      ae.n.exp.at(ae.ec(w), w, t, neg, d, ds, fs)

# what follows a number's digits: a ".", an exponent, or its end
type ae.NC is Data:
  ae.NDot{}
  ae.NExp{}
  ae.NEnd{}

def ae.nc(dot: Bool, +w: U32) -> ae.NC:
  ae.if(ae.NC, dot && U32.is_eq(w, 46), u => ae.NDot{},
  u => ae.if(ae.NC, U32.is_eq(w, 101) || U32.is_eq(w, 69), v => ae.NExp{}, v => ae.NEnd{}))

def ae.n.tail.at(k: ae.NC, +w: U32, +t: List<&2, U32>, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match k:
    case ae.NExp{}:
      ae.n.exp(neg, d, ds, fs, t)
    case x:
      ae.n.tk(neg, d, ds, fs, J.js.ENone{}, Con{w, t})

# after a fraction's digits: an exponent, or the number's end
def ae.n.tail(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      ae.n.tk(neg, d, ds, fs, J.js.ENone{}, [])
    case Con{+w, +t}:
      ae.n.tail.at(ae.nc(False{}, w), w, t, neg, d, ds, fs)

def ae.n.frac.end(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, s: ae.Span) -> Result<&2, &2, String, ae.Tk>:
  match s:
    case ae.Span{fs, r}:
      ae.n.tail(neg, d, ds, fs, r)

def ae.n.frac.at(dig: Bool, +w: U32, t: List<&2, U32>, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match dig:
    case True{}:
      ae.n.frac.end(neg, d, ds, ae.span(Con{w, t}))
    case False{}:
      Fail{ae.n.byte(w)}

# after a "."
def ae.n.frac(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.n.end()}
    case Con{+w, t}:
      ae.n.frac.at(ae.digit(w), w, t, neg, d, ds)

def ae.n.after.at(k: ae.NC, +w: U32, +t: List<&2, U32>, neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>) -> Result<&2, &2, String, ae.Tk>:
  match k:
    case ae.NDot{}:
      ae.n.frac(neg, d, ds, t)
    case ae.NExp{}:
      ae.n.exp(neg, d, ds, fs, t)
    case ae.NEnd{}:
      ae.n.tk(neg, d, ds, fs, J.js.ENone{}, Con{w, t})

# after an integer part's digits: a ".", an exponent, or the number's end
def ae.n.after(neg: Bool, d: J.js.D, ds: List<&2, J.js.D>, fs: List<&2, J.js.D>, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      ae.n.tk(neg, d, ds, fs, J.js.ENone{}, [])
    case Con{+w, +t}:
      ae.n.after.at(ae.nc(True{}, w), w, t, neg, d, ds, fs)

def ae.n.zero.at(dig: Bool, +w: U32, +t: List<&2, U32>, neg: Bool) -> Result<&2, &2, String, ae.Tk>:
  match dig:
    case True{}:
      Fail{"Number literal with leading zero"}
    case False{}:
      ae.n.after.at(ae.nc(True{}, w), w, t, neg, J.js.D0{}, [], [])

# after a leading 0
def ae.n.zero(neg: Bool, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      ae.n.tk(neg, J.js.D0{}, [], [], J.js.ENone{}, [])
    case Con{+w, +t}:
      ae.n.zero.at(ae.digit(w), w, t, neg)

def ae.n.int(neg: Bool, d: J.js.D, s: ae.Span) -> Result<&2, &2, String, ae.Tk>:
  match s:
    case ae.Span{ds, r}:
      ae.n.after(neg, d, ds, [], r)

def ae.n.first(neg: Bool, d: J.js.D, +t: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match d:
    case J.js.D0{}:
      ae.n.zero(neg, t)
    case x:
      ae.n.int(neg, x, ae.span(t))

def ae.n.start(neg: Bool, m: Maybe<&2, J.js.D>, +w: U32, +t: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match m:
    case None{}:
      Fail{ae.n.byte(w)}
    case Some{d}:
      ae.n.first(neg, d, t)

# a number (bs: after its "-", if any)
def ae.number(neg: Bool, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.n.end()}
    case Con{+w, +t}:
      ae.n.start(neg, J.js.d.of(w), w, t)

# Values
# ------

def ae.prefix(p: List<&2, U32>, s: List<&2, U32>) -> Bool:
  match p s:
    case Nil{} x:
      True{}
    case Con{+a, pt} Con{+b, st}:
      U32.is_eq(a, b) && ae.prefix(pt, st)
    case x y:
      False{}

def ae.word.at(ok: Bool, +t: List<&2, U32>, +n: Nat, v: J.js.Json, +wbs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match ok:
    case True{}:
      Done{ae.Tk{v, List.drop(&2, U32, t, n)}}
    case False{}:
      Fail{ae.unexpected(wbs, "JSON value")}

# null, true or false (t: after its first letter; wbs: from it)
def ae.word(+t: List<&2, U32>, +want: List<&2, U32>, v: J.js.Json, +wbs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  ae.word.at(ae.prefix(want, t), t, List.length(&2, U32, want), v, wbs)

def ae.str.tk(r: Result<&2, &2, String, ae.Got>) -> Result<&2, &2, String, ae.Tk>:
  match r:
    case Fail{m}:
      Fail{m}
    case Done{ae.Got{s, rest}}:
      Done{ae.Tk{J.js.Str{s}, rest}}

# a value starting with w (tokenCase); nest reads an array or an object
def ae.tok(k: ae.Kind, +w: U32, +t: List<&2, U32>, nest: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match k:
    case ae.KObj{}:
      nest(ae.MObj{}, t)
    case ae.KArr{}:
      nest(ae.MArr{}, t)
    case ae.KStr{}:
      ae.str.tk(ae.string(t))
    case ae.KMinus{}:
      ae.number(True{}, t)
    case ae.KDigit{}:
      ae.number(False{}, Con{w, t})
    case ae.KN{}:
      ae.word(t, [117, 108, 108], J.js.Null{}, Con{w, t})
    case ae.KT{}:
      ae.word(t, [114, 117, 101], J.js.Bool{True{}}, Con{w, t})
    case ae.KF{}:
      ae.word(t, [97, 108, 115, 101], J.js.Bool{False{}}, Con{w, t})
    case ae.KOther{}:
      Fail{ae.unexpected(Con{w, t}, "JSON value")}

def ae.then(r: Result<&2, &2, String, ae.Tk>, k: J.js.Json -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{ae.Tk{v, rest}}:
      k(v, rest)

def ae.val(bs: List<&2, U32>, nest: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof("JSON value")}
    case Con{+w, +t}:
      ae.tok(ae.kind(w), w, t, nest)

def ae.arr0.at(end: Bool, +w: U32, +t: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match end:
    case True{}:
      Done{ae.Tk{J.js.Arr{[]}, t}}
    case False{}:
      ae.then(ae.tok(ae.kind(w), w, t, r1), v => rest => r2(ae.MArr1{[v]}, rest))

# after "[" (goA)
def ae.arr0(bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof("JSON value or ]")}
    case Con{+w, +t}:
      ae.arr0.at(U32.is_eq(w, 93), w, t, r1, r2)

def ae.arr1.at(p: ae.Pun, +w: U32, +t: List<&2, U32>, acc: List<&2, J.js.Json>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match p:
    case ae.PEndA{}:
      Done{ae.Tk{J.js.Arr{List.reverse(&2, J.js.Json, acc)}, t}}
    case ae.PComma{}:
      ae.then(r1(ae.MVal{}, t), v => rest => r2(ae.MArr1{v <> acc}, rest))
    case x:
      Fail{ae.unexpected(Con{w, t}, ", or ]")}

# after an array's element (goA1; acc: the elements, last first)
def ae.arr1(acc: List<&2, J.js.Json>, bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof(", or ]")}
    case Con{+w, +t}:
      ae.arr1.at(ae.pun(w), w, t, acc, r1, r2)

def ae.colon.at(c: Bool, +w: U32, +t: List<&2, U32>, k: String, ks: List<&2, String>, vs: List<&2, J.js.Json>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match c:
    case True{}:
      ae.then(r1(ae.MVal{}, t), v => rest => r2(ae.MObj1{k <> ks, v <> vs}, rest))
    case False{}:
      Fail{ae.unexpected(Con{w, t}, ":")}

def ae.colon(k: String, ks: List<&2, String>, vs: List<&2, J.js.Json>, bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof(":")}
    case Con{+w, +t}:
      ae.colon.at(U32.is_eq(w, 58), w, t, k, ks, vs, r1, r2)

def ae.pair.got(r: Result<&2, &2, String, ae.Got>, ks: List<&2, String>, vs: List<&2, J.js.Json>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{ae.Got{k, rest}}:
      ae.colon(k, ks, vs, ae.skip(rest), r1, r2)

# a key, ":" and a value (bs: after the key's opening quote)
def ae.pair(ks: List<&2, String>, vs: List<&2, J.js.Json>, bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  ae.pair.got(ae.string(bs), ks, vs, r1, r2)

def ae.obj0.at(p: ae.Pun, +w: U32, +t: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match p:
    case ae.PQuote{}:
      ae.pair([], [], t, r1, r2)
    case ae.PEndO{}:
      Done{ae.Tk{J.js.Obj{[], []}, t}}
    case x:
      Fail{ae.unexpected(Con{w, t}, "record key literal or }")}

# after "{" (goR)
def ae.obj0(bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof("record key literal or }")}
    case Con{+w, +t}:
      ae.obj0.at(ae.pun(w), w, t, r1, r2)

def ae.key.at(q: Bool, t: List<&2, U32>, +at: List<&2, U32>, ks: List<&2, String>, vs: List<&2, J.js.Json>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match q:
    case True{}:
      ae.pair(ks, vs, t, r1, r2)
    case False{}:
      Fail{ae.unexpected(at, "key literal")}

# after "," in an object: the next key (at: from the ",", which aeson quotes)
def ae.key(ks: List<&2, String>, vs: List<&2, J.js.Json>, bs: List<&2, U32>, +at: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof("key literal")}
    case Con{+w, t}:
      ae.key.at(U32.is_eq(w, 34), t, at, ks, vs, r1, r2)

def ae.obj1.at(p: ae.Pun, +w: U32, +t: List<&2, U32>, ks: List<&2, String>, vs: List<&2, J.js.Json>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match p:
    case ae.PComma{}:
      ae.key(ks, vs, ae.skip(t), Con{w, t}, r1, r2)
    case ae.PEndO{}:
      Done{ae.Tk{J.js.Obj{List.reverse(&2, String, ks), List.reverse(&2, J.js.Json, vs)}, t}}
    case x:
      Fail{ae.unexpected(Con{w, t}, ", or }")}

# after an object's pair (goR1; ks, vs: the pairs, last first)
def ae.obj1(ks: List<&2, String>, vs: List<&2, J.js.Json>, bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match bs:
    case Nil{}:
      Fail{ae.eof(", or }")}
    case Con{+w, +t}:
      ae.obj1.at(ae.pun(w), w, t, ks, vs, r1, r2)

def ae.mode(m: ae.Mode, bs: List<&2, U32>, r1: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>, r2: ae.Mode -> List<&2, U32> -> Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, ae.Tk>:
  match m:
    case ae.MVal{}:
      ae.val(bs, r1)
    case ae.MArr{}:
      ae.arr0(bs, r1, r2)
    case ae.MArr1{acc}:
      ae.arr1(acc, bs, r1, r2)
    case ae.MObj{}:
      ae.obj0(bs, r1, r2)
    case ae.MObj1{ks, vs}:
      ae.obj1(ks, vs, bs, r1, r2)

def ae.go(+fuel: Nat, m: ae.Mode, bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  match fuel:
    case 0n:
      Fail{ae.eof("JSON value")}
    case 1n+f:
      ae.mode(m, ae.skip(bs), a => b => ae.go(f, a, b), a => b => ae.go(f, a, b))

# a JSON value read from bytes, and the bytes after it
def ae.parse(+bs: List<&2, U32>) -> Result<&2, &2, String, ae.Tk>:
  ae.go(Nat.add(List.length(&2, U32, bs), 2n), ae.MVal{}, bs)

# Numbers' values (Data.Scientific)
# ---------------------------------

# a small integer: its sign and size
type ae.Z is Data:
  ae.Z{neg: Bool, n: Nat}

def ae.z.mk(neg: Bool, +n: Nat) -> ae.Z:
  ae.Z{neg && Bool.not(Nat.is_eq(n, 0n)), n}

# x - y
def ae.z.diff(+x: Nat, +y: Nat) -> ae.Z:
  ae.if(ae.Z, Nat.is_ge(x, y), u => ae.Z{False{}, Nat.sub(x, y)}, u => ae.Z{True{}, Nat.sub(y, x)})

def ae.z.add(a: ae.Z, b: ae.Z) -> ae.Z:
  match a b:
    case ae.Z{False{}, x} ae.Z{False{}, y}:
      ae.Z{False{}, Nat.add(x, y)}
    case ae.Z{True{}, x} ae.Z{True{}, y}:
      ae.Z{True{}, Nat.add(x, y)}
    case ae.Z{False{}, +x} ae.Z{True{}, +y}:
      ae.z.diff(x, y)
    case ae.Z{True{}, +x} ae.Z{False{}, +y}:
      ae.z.diff(y, x)

def ae.z.show(z: ae.Z) -> String:
  match z:
    case ae.Z{True{}, n}:
      "-" ++ Nat.show(n)
    case ae.Z{False{}, n}:
      Nat.show(n)

def ae.drop0.at(d: J.js.D, +t: List<&2, J.js.D>, more: Unit -> List<&2, J.js.D>) -> List<&2, J.js.D>:
  match d:
    case J.js.D0{}:
      more(Unit{})
    case x:
      x <> t

# digits without their leading zeros
def ae.drop0(ds: List<&2, J.js.D>) -> List<&2, J.js.D>:
  match ds:
    case Nil{}:
      []
    case Con{d, +t}:
      ae.drop0.at(d, t, u => ae.drop0(t))

def ae.e.val.of(neg: Bool, +ds: List<&2, J.js.D>) -> ae.Z:
  ae.z.mk(neg, ae.if(Nat, Nat.is_le(List.length(&2, J.js.D, ds), 9n), u => J.js.ds.val(ds, 0n), u => 1000000000n))

# an exponent's value (ten digits or more: 10^9)
def ae.e.val(e: J.js.Exp) -> ae.Z:
  match e:
    case J.js.ENone{}:
      ae.Z{False{}, 0n}
    case J.js.ESome{neg, d, ds}:
      ae.e.val.of(neg, ae.drop0(d <> ds))

# A number's value: its digits cs (none for zero; else neither leading nor
# trailing zeros) times 10^x
type ae.Sci is Data:
  ae.Sci{cs: List<&2, J.js.D>, x: ae.Z}

def ae.sci.trail(+rev: List<&2, J.js.D>, +rev0: List<&2, J.js.D>, x: ae.Z) -> ae.Sci:
  ae.Sci{List.reverse(&2, J.js.D, rev0), ae.z.add(x, ae.Z{False{}, Nat.sub(List.length(&2, J.js.D, rev), List.length(&2, J.js.D, rev0))})}

def ae.sci.lead(+cs: List<&2, J.js.D>, x: ae.Z) -> ae.Sci:
  ae.sci.trail(List.reverse(&2, J.js.D, cs), ae.drop0(List.reverse(&2, J.js.D, cs)), x)

# the value of integer digits ids, fraction digits fs and exponent e
def ae.sci(ids: List<&2, J.js.D>, +fs: List<&2, J.js.D>, e: J.js.Exp) -> ae.Sci:
  ae.sci.lead(ae.drop0(List.append(&2, J.js.D, ids, fs)), ae.z.add(ae.e.val(e), ae.z.mk(True{}, List.length(&2, J.js.D, fs))))

def ae.dchar(d: J.js.D) -> String:
  SCon{Chr{J.js.d.code(d)}, SNil{}}

def ae.dstr(ds: List<&2, J.js.D>) -> String:
  match ds:
    case Nil{}:
      ""
    case Con{d, t}:
      SCon{Chr{J.js.d.code(d)}, ae.dstr(t)}

def ae.minus(neg: Bool) -> String:
  match neg:
    case True{}:
      "-"
    case False{}:
      ""

def ae.sci.expo.at(c: J.js.D, t: List<&2, J.js.D>, e: ae.Z) -> String:
  match t:
    case Nil{}:
      ae.dchar(c) ++ ".0e" ++ ae.z.show(ae.z.add(e, ae.Z{True{}, 1n}))
    case Con{d, u}:
      ae.dchar(c) ++ "." ++ ae.dstr(Con{d, u}) ++ "e" ++ ae.z.show(ae.z.add(e, ae.Z{True{}, 1n}))

# 0.d1d2.. x 10^e written with an exponent (fmtAsExponent)
def ae.sci.expo(cs: List<&2, J.js.D>, e: ae.Z) -> String:
  match cs:
    case Nil{}:
      "0.0e0"
    case Con{c, t}:
      ae.sci.expo.at(c, t, e)

def ae.sci.fix(n: Nat, cs: List<&2, J.js.D>, acc: String) -> String:
  match n cs:
    case 0n Nil{}:
      acc ++ ".0"
    case 0n Con{c, t}:
      acc ++ "." ++ ae.dstr(Con{c, t})
    case 1n+k Nil{}:
      ae.sci.fix(k, [], acc ++ "0")
    case 1n+k Con{c, t}:
      ae.sci.fix(k, t, acc ++ ae.dchar(c))

# 0.d1d2.. x 10^n written plainly (fmtAsFixed)
def ae.sci.fixed(+cs: List<&2, J.js.D>, +n: Nat) -> String:
  ae.if(String, Nat.is_eq(n, 0n), u => "0." ++ ae.dstr(cs), u => ae.sci.fix(n, cs, ""))

def ae.sci.fmt(+cs: List<&2, J.js.D>, e: ae.Z) -> String:
  match e:
    case ae.Z{True{}, n}:
      ae.sci.expo(cs, ae.Z{True{}, n})
    case ae.Z{False{}, +n}:
      ae.if(String, Nat.is_gt(n, 7n), u => ae.sci.expo(cs, ae.Z{False{}, n}), u => ae.sci.fixed(cs, n))

def ae.sci.show.at(neg: Bool, cs: List<&2, J.js.D>, x: ae.Z) -> String:
  match cs:
    case Nil{}:
      "0.0"
    case Con{c, +t}:
      ae.minus(neg) ++ ae.sci.fmt(Con{c, t}, ae.z.add(ae.Z{False{}, Nat.add(List.length(&2, J.js.D, t), 1n)}, x))

# a number as Scientific's show writes it
def ae.sci.show(neg: Bool, s: ae.Sci) -> String:
  match s:
    case ae.Sci{cs, x}:
      ae.sci.show.at(neg, cs, x)

# Decoders
# --------

# where in a value: an object's key, an array's index
type ae.Pe is Data:
  ae.K{k: String}
  ae.Ix{i: Nat}

type ae.Err is Data:
  ae.Err{path: List<&2, ae.Pe>, msg: String}

def ae.no(-X: Data, +m: String) -> Result<&2, &2, ae.Err, X>:
  Fail{ae.Err{[], m}}

def ae.type.of(j: J.js.Json) -> String:
  match j:
    case J.js.Null{}:
      "Null"
    case J.js.Bool{b}:
      "Boolean"
    case J.js.Number{n}:
      "Number"
    case J.js.Str{s}:
      "String"
    case J.js.Arr{xs}:
      "Array"
    case J.js.Obj{ks, vs}:
      "Object"

# typeMismatch
def ae.mismatch(-X: Data, +want: String, j: J.js.Json) -> Result<&2, &2, ae.Err, X>:
  ae.no(X, "expected " ++ want ++ ", but encountered " ++ ae.type.of(j))

# prependContext
def ae.ctx(-X: Data, +name: String, r: Result<&2, &2, ae.Err, X>) -> Result<&2, &2, ae.Err, X>:
  match r:
    case Fail{ae.Err{p, m}}:
      Fail{ae.Err{p, "parsing " ++ name ++ " failed, " ++ m}}
    case Done{x}:
      Done{x}

# <?>: a failure inside, at e
def ae.at(-X: Data, e: ae.Pe, r: Result<&2, &2, ae.Err, X>) -> Result<&2, &2, ae.Err, X>:
  match r:
    case Fail{ae.Err{p, m}}:
      Fail{ae.Err{e <> p, m}}
    case Done{x}:
      Done{x}

def ae.value(j: J.js.Json) -> Result<&2, &2, ae.Err, J.js.Json>:
  Done{j}

def ae.text(j: J.js.Json) -> Result<&2, &2, ae.Err, String>:
  match j:
    case J.js.Str{s}:
      Done{s}
    case x:
      ae.ctx(String, "Text", ae.mismatch(String, "String", x))

def ae.bool(j: J.js.Json) -> Result<&2, &2, ae.Err, Bool>:
  match j:
    case J.js.Bool{b}:
      Done{b}
    case x:
      ae.mismatch(Bool, "Bool", x)

def ae.int.digits(cs: List<&2, J.js.D>, x: ae.Z) -> Maybe<&2, String>:
  match cs x:
    case Nil{} y:
      Some{"0"}
    case Con{c, t} ae.Z{True{}, n}:
      None{}
    case Con{+c, +t} ae.Z{False{}, +n}:
      ae.if(Maybe<&2, String>, Nat.is_le(Nat.add(List.length(&2, J.js.D, Con{c, t}), n), 19n),
        u => Some{ae.dstr(Con{c, t}) ++ String.repeat("0", n)}, u => None{})

def ae.sci.why(neg: Bool, s: ae.Sci) -> String:
  "value is either floating or will cause over or underflow " ++ ae.sci.show(neg, s)

def ae.int.at(m: Maybe<&2, String>, +neg: Bool, +s: ae.Sci) -> Result<&2, &2, ae.Err, I.in.I>:
  match m:
    case None{}:
      ae.no(I.in.I, ae.sci.why(neg, s))
    case Some{+ds}:
      ae.if(Result<&2, &2, ae.Err, I.in.I>, I.in.fits(neg, ds), u => Done{I.in.mk(neg, ds)}, u => ae.no(I.in.I, ae.sci.why(neg, s)))

def ae.int.sci(+neg: Bool, +s: ae.Sci) -> Result<&2, &2, ae.Err, I.in.I>:
  match s:
    case ae.Sci{+cs, +x}:
      ae.int.at(ae.int.digits(cs, x), neg, ae.Sci{cs, x})

# a number as a bounded integer (toBoundedInteger: whole, within Int64)
def ae.int.of(n: J.js.Num) -> Result<&2, &2, ae.Err, I.in.I>:
  match n:
    case J.js.N{+neg, d, ds, fs, e}:
      ae.int.sci(neg, ae.sci(d <> ds, fs, e))

# Int or Int64 (parseBoundedIntegral name)
def ae.int(+name: String, j: J.js.Json) -> Result<&2, &2, ae.Err, I.in.I>:
  match j:
    case J.js.Number{n}:
      ae.ctx(I.in.I, name, ae.int.of(n))
    case x:
      ae.ctx(I.in.I, name, ae.mismatch(I.in.I, "Number", x))

def ae.i(j: J.js.Json) -> Result<&2, &2, ae.Err, I.in.I>:
  ae.int("Int", j)

def ae.i64(j: J.js.Json) -> Result<&2, &2, ae.Err, I.in.I>:
  ae.int("Int64", j)

def ae.maybe.got(-X: Data, r: Result<&2, &2, ae.Err, X>) -> Result<&2, &2, ae.Err, Maybe<&2, X>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{x}:
      Done{Some{x}}

# Maybe: null is None
def ae.maybe(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, j: J.js.Json) -> Result<&2, &2, ae.Err, Maybe<&2, X>>:
  match j:
    case J.js.Null{}:
      Done{None{}}
    case x:
      ae.maybe.got(X, dec(x))

def ae.mtext(j: J.js.Json) -> Result<&2, &2, ae.Err, Maybe<&2, String>>:
  ae.maybe(~String, ~ae.text, j)

def ae.mi(j: J.js.Json) -> Result<&2, &2, ae.Err, Maybe<&2, I.in.I>>:
  ae.maybe(~I.in.I, ~ae.i, j)

def ae.items.cons(-X: Data, x: X, r: Result<&2, &2, ae.Err, List<&2, X>>) -> Result<&2, &2, ae.Err, List<&2, X>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{xs}:
      Done{x <> xs}

def ae.items.at(-X: Data, r: Result<&2, &2, ae.Err, X>, more: Unit -> Result<&2, &2, ae.Err, List<&2, X>>) -> Result<&2, &2, ae.Err, List<&2, X>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{x}:
      ae.items.cons(X, x, more(Unit{}))

def ae.items(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, xs: List<&2, J.js.Json>, +i: Nat) -> Result<&2, &2, ae.Err, List<&2, X>>:
  match xs:
    case Nil{}:
      Done{[]}
    case Con{x, rest}:
      ae.items.at(X, ae.at(X, ae.Ix{i}, dec(x)), u => ae.items(~X, ~dec, rest, Nat.add(i, 1n)))

# a list: each element at its index, the first that does not read saying why
def ae.list(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, j: J.js.Json) -> Result<&2, &2, ae.Err, List<&2, X>>:
  match j:
    case J.js.Arr{xs}:
      ae.items(~X, ~dec, xs, 0n)
    case x:
      ae.ctx(List<&2, X>, "[]", ae.mismatch(List<&2, X>, "Array", x))

# a record (withObject name: name is "Module.Type(Constructor)")
def ae.object(~X: Data, ~f: @+ks: List<&2, String> -> @+vs: List<&2, J.js.Json> -> Result<&2, &2, ae.Err, X>, +name: String, j: J.js.Json) -> Result<&2, &2, ae.Err, X>:
  match j:
    case J.js.Obj{+ks, +vs}:
      f(ks, vs)
    case x:
      ae.ctx(X, name, ae.mismatch(X, "Object", x))

def ae.field.got(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, m: Maybe<&2, J.js.Json>, +ctx: String, +label: String, omit: Maybe<&2, X>) -> Result<&2, &2, ae.Err, X>:
  match m omit:
    case Some{v} o:
      ae.at(X, ae.K{label}, dec(v))
    case None{} Some{d}:
      Done{d}
    case None{} None{}:
      ae.no(X, "parsing " ++ ctx ++ " failed, key " ++ ae.show.s(label) ++ " not found")

# a record's field: its value read by dec, at the key; missing, omit when it
# may be omitted (a Maybe field: None), else "key ... not found"
def ae.field(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, +ks: List<&2, String>, +vs: List<&2, J.js.Json>, +ctx: String, +label: String, omit: Maybe<&2, X>) -> Result<&2, &2, ae.Err, X>:
  ae.field.got(~X, ~dec, J.js.find(ks, vs, label), ctx, label, omit)

# Where, as aeson writes a path
# ----------------------------

def ae.alpha(+c: U32) -> Bool:
  (U32.is_ge(c, 65) && U32.is_le(c, 90)) || (U32.is_ge(c, 97) && U32.is_le(c, 122))

def ae.alnums(s: String) -> Bool:
  match s:
    case SNil{}:
      True{}
    case SCon{Chr{+c}, t}:
      (ae.alpha(c) || ae.digit(c)) && ae.alnums(t)

# a key written ".k" (a letter, then letters and digits: the keys here are
# ASCII)
def ae.ident(s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+c}, t}:
      ae.alpha(c) && ae.alnums(t)

def ae.esc.key(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      ae.if(String, U32.is_eq(c, 39) || U32.is_eq(c, 92), u => SCon{Chr{92}, SCon{Chr{c}, SNil{}}}, u => SCon{Chr{c}, SNil{}}) ++ ae.esc.key(t)

def ae.key.text(+k: String) -> String:
  ae.if(String, ae.ident(k), u => "." ++ k, u => "['" ++ ae.esc.key(k) ++ "']")

def ae.path(ps: List<&2, ae.Pe>) -> String:
  match ps:
    case Nil{}:
      ""
    case Con{ae.K{k}, rest}:
      ae.key.text(k) ++ ae.path(rest)
    case Con{ae.Ix{i}, rest}:
      "[" ++ Nat.show(i) ++ "]" ++ ae.path(rest)

# eitherDecode
# ------------

def ae.fin(-X: Data, r: Result<&2, &2, ae.Err, X>, sp: Bool) -> Result<&2, &2, String, X>:
  match r sp:
    case Fail{ae.Err{p, m}} s:
      Fail{"Error in $" ++ ae.path(p) ++ ": " ++ m}
    case Done{x} True{}:
      Done{x}
    case Done{x} False{}:
      Fail{"Trailing garbage"}

def ae.decode.got(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, r: Result<&2, &2, String, ae.Tk>) -> Result<&2, &2, String, X>:
  match r:
    case Fail{m}:
      Fail{m}
    case Done{ae.Tk{v, rest}}:
      ae.fin(X, dec(v), ae.spaces(rest))

# a body's bytes read by dec, as eitherDecode reads them
def ae.decode(~X: Data, ~dec: J.js.Json -> Result<&2, &2, ae.Err, X>, +bs: List<&2, U32>) -> Result<&2, &2, String, X>:
  ae.decode.got(~X, ~dec, ae.parse(bs))
