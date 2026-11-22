import Base
import ../../bend-json/Json.bend as J
import ../../bend-text/Text.bend as X
import ../../bend-sha2/Sha2.bend as Sha
import ../../bend-radix/Radix.bend as Rx
import ../../bend-wire/Wire.bend as W

# Util: the small things the backend's modules share (Util.hs): a JSON
# value read field by field (the providers' answers), `k=v` lists (cookies
# use ";", the providers' signature headers ","), HMAC-SHA-256 in hex (both
# providers sign their webhooks with it) and an equality of digests that
# looks at every byte; and what the requests to the providers are made of:
# URLs and forms encoded as http-types encodes them.
#
# Every def is prefixed `ut.` (a program's defs share one namespace).

# A choice whose branches are computed only when taken
def ut.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

# JSON, field by field
# --------------------

# an object's field (field)
def ut.field(+k: String, m: Maybe<&2, J.js.Json>) -> Maybe<&2, J.js.Json>:
  match m:
    case None{}:
      None{}
    case Some{j}:
      J.js.get(j, k)

def ut.str.of(m: Maybe<&2, J.js.Json>) -> Maybe<&2, String>:
  match m:
    case Some{J.js.Str{s}}:
      Some{s}
    case x:
      None{}

# a string-valued field (strField)
def ut.str(+k: String, m: Maybe<&2, J.js.Json>) -> Maybe<&2, String>:
  ut.str.of(ut.field(k, m))

def ut.digits(ds: List<&2, J.js.D>, out: String) -> String:
  match ds:
    case Nil{}:
      out
    case Con{d, rest}:
      ut.digits(rest, SCon{Chr{J.js.d.code(d)}, out})

def ut.minus(neg: Bool, s: String) -> String:
  match neg:
    case True{}:
      "-" ++ s
    case False{}:
      s

# a number's integer part, as Haskell's `show (truncate n :: Integer)`
# writes it for the numbers Mercado Pago sends (no exponent)
def ut.whole(n: J.js.Num) -> String:
  match n:
    case J.js.N{neg, d, ds, frac, exp}:
      ut.minus(neg, String.reverse(ut.digits(d <> ds, "")))

def ut.id.of(m: Maybe<&2, J.js.Json>) -> Maybe<&2, String>:
  match m:
    case Some{J.js.Str{s}}:
      Some{s}
    case Some{J.js.Number{n}}:
      Some{ut.whole(n)}
    case x:
      None{}

# an id field, which Mercado Pago sends as a number or a string (idField)
def ut.id(+k: String, m: Maybe<&2, J.js.Json>) -> Maybe<&2, String>:
  ut.id.of(ut.field(k, m))

# k=v lists
# ---------

type ut.KV is Data:
  ut.KV{k: String, v: String}

def ut.kv.of(t: X.tx.Two) -> ut.KV:
  match t:
    case X.tx.Two{k, v}:
      ut.KV{k, String.drop(v, 1n)}

def ut.kvs.go(ps: List<&2, String>) -> List<&2, ut.KV>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      ut.kv.of(X.tx.break.on("=", X.tx.strip(p))) <> ut.kvs.go(rest)

# `k=v<sep>k2=v2` read (kvPairs): cut at each separator, each piece
# stripped, then cut at its first "=" (the value without it; none: "")
def ut.kvs(+sep: String, +t: String) -> List<&2, ut.KV>:
  ut.kvs.go(X.tx.split.on(sep, t))

def ut.lookup.at(hit: Bool, v: String, more: Unit -> Maybe<&2, String>) -> Maybe<&2, String>:
  match hit:
    case True{}:
      Some{v}
    case False{}:
      more(Unit{})

# the first value under k (lookup)
def ut.lookup(kvs: List<&2, ut.KV>, +k: String) -> Maybe<&2, String>:
  match kvs:
    case Nil{}:
      None{}
    case Con{ut.KV{+k2, v}, rest}:
      ut.lookup.at(String.eq(k2, k), v, u => ut.lookup(rest, k))

# every value under k, in order
def ut.all.at(hit: Bool, v: String, rest: List<&2, String>) -> List<&2, String>:
  match hit:
    case True{}:
      v <> rest
    case False{}:
      rest

def ut.all(kvs: List<&2, ut.KV>, +k: String) -> List<&2, String>:
  match kvs:
    case Nil{}:
      []
    case Con{ut.KV{+k2, v}, rest}:
      ut.all.at(String.eq(k2, k), v, ut.all(rest, k))

# HMAC-SHA-256
# ------------

def ut.zeros(n: Nat) -> List<&2, U32>:
  List.replicate(U32, n, 0)

def ut.xors(ks: List<&2, U32>, +x: U32) -> List<&2, U32>:
  match ks:
    case Nil{}:
      []
    case Con{k, rest}:
      U32.xor(k, x) <> ut.xors(rest, x)

def ut.key.pad(+k: List<&2, U32>) -> List<&2, U32>:
  List.append(&2, U32, k, ut.zeros(Nat.sub(64n, List.length(&2, U32, k))))

# the key as a block: hashed when longer than one, then zeros to 64 bytes
def ut.key.block(+k: List<&2, U32>) -> List<&2, U32>:
  ut.key.pad(Bool.pick(List<&2, U32>, Nat.is_gt(List.length(&2, U32, k), 64n), Sha.sha.digest(k), k))

def ut.hmac.k(+k: List<&2, U32>, +msg: List<&2, U32>) -> List<&2, U32>:
  Sha.sha.digest(List.append(&2, U32, ut.xors(k, 92), Sha.sha.digest(List.append(&2, U32, ut.xors(k, 54), msg))))

# HMAC-SHA-256 (RFC 2104) of the message's bytes under the key's
def ut.hmac(+key: List<&2, U32>, +msg: List<&2, U32>) -> List<&2, U32>:
  ut.hmac.k(ut.key.block(key), msg)

# its lower-case hex, as both providers sign (hmacHex: the secret's UTF-8
# as the key)
def ut.hmac.hex(+secret: String, +msg: List<&2, U32>) -> String:
  Rx.rx.hex(ut.hmac(W.wr.utf8.of(secret), msg))

def ut.diff(xs: List<&2, U32>, ys: List<&2, U32>, +acc: U32) -> U32:
  match xs ys:
    case Con{x, xt} Con{y, yt}:
      ut.diff(xt, yt, U32.or(acc, U32.xor(x, y)))
    case a b:
      acc

# Equal, looking at every byte whatever came before (constantTimeEq)
def ut.same(+a: List<&2, U32>, +b: List<&2, U32>) -> Bool:
  Nat.is_eq(List.length(&2, U32, a), List.length(&2, U32, b)) && U32.is_eq(ut.diff(a, b, 0), 0)

# Encoding for URLs and forms
# ---------------------------

def ut.hexd(+n: U32) -> U32:
  Bool.pick(U32, U32.is_lt(n, 10), (n + 48 : U32), (n + 55 : U32))

def ut.plain(+b: U32) -> Bool:
  (U32.is_ge(b, 65) && U32.is_le(b, 90)) || (U32.is_ge(b, 97) && U32.is_le(b, 122)) || (U32.is_ge(b, 48) && U32.is_le(b, 57))
    || U32.is_eq(b, 45) || U32.is_eq(b, 95) || U32.is_eq(b, 46) || U32.is_eq(b, 126)

def ut.enc.one(+b: U32) -> String:
  Bool.pick(String, ut.plain(b), SCon{Chr{b}, SNil{}},
    SCon{Chr{37}, SCon{Chr{ut.hexd(U32.shrn(b, 4n))}, SCon{Chr{ut.hexd(U32.and(b, 15))}, SNil{}}}})

def ut.enc.bytes(bs: List<&2, U32>) -> String:
  match bs:
    case Nil{}:
      ""
    case Con{+b, rest}:
      ut.enc.one(b) ++ ut.enc.bytes(rest)

# A text %-encoded as http-types' urlEncode True does: its UTF-8, the
# letters, digits and "-_.~" as they are, every other byte %XX (upper case)
def ut.enc(s: String) -> String:
  ut.enc.bytes(W.wr.utf8.of(s))

def ut.pairs(kvs: List<&2, ut.KV>) -> List<&2, String>:
  match kvs:
    case Nil{}:
      []
    case Con{ut.KV{k, v}, rest}:
      (ut.enc(k) ++ "=" ++ ut.enc(v)) <> ut.pairs(rest)

# a query or a form (renderSimpleQuery: "k=v" joined by "&")
def ut.form(kvs: List<&2, ut.KV>) -> String:
  String.join(ut.pairs(kvs), "&")
