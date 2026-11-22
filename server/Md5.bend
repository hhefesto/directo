import Base

# Md5: MD5 (RFC 1321) over bytes (0..255, one List cell each), the
# cryptohash-md5 that postgresql-simple-migration names a script by: a
# migration's checksum is the base 64 of its script's MD5 (Migrate.bend).
# Its meaning is the RFC's: probe/Md5.bend checks it on the RFC's test
# suite (A.5) and on padding's edges.
#
# MD5 is not for secrets (it is broken for collisions); here it only names
# a script, as the Haskell migrator does, so that a database it migrated
# reads the same to this one.
#
# Every def is prefixed `md5.` (a program's defs share one namespace).

# the state A, B, C, D
type md5.S is Data:
  md5.S{a: U32, b: U32, c: U32, d: U32}

def md5.s0() -> md5.S:
  md5.S{1732584193, 4023233417, 2562383102, 271733878}

# a round's function
type md5.Fn is Data:
  md5.F{}
  md5.G{}
  md5.H{}
  md5.I{}

# The four rounds' constants (floor(2^32 * |sin(i)|), i from 1), shifts and
# the word each step takes
# ---------------------------------------------------------------------

def md5.k1() -> List<&2, U32>:
  [3614090360, 3905402710, 606105819, 3250441966, 4118548399, 1200080426, 2821735955, 4249261313,
   1770035416, 2336552879, 4294925233, 2304563134, 1804603682, 4254626195, 2792965006, 1236535329]

def md5.k2() -> List<&2, U32>:
  [4129170786, 3225465664, 643717713, 3921069994, 3593408605, 38016083, 3634488961, 3889429448,
   568446438, 3275163606, 4107603335, 1163531501, 2850285829, 4243563512, 1735328473, 2368359562]

def md5.k3() -> List<&2, U32>:
  [4294588738, 2272392833, 1839030562, 4259657740, 2763975236, 1272893353, 4139469664, 3200236656,
   681279174, 3936430074, 3572445317, 76029189, 3654602809, 3873151461, 530742520, 3299628645]

def md5.k4() -> List<&2, U32>:
  [4096336452, 1126891415, 2878612391, 4237533241, 1700485571, 2399980690, 4293915773, 2240044497,
   1873313359, 4264355552, 2734768916, 1309151649, 4149444226, 3174756917, 718787259, 3951481745]

def md5.r1() -> List<&2, Nat>:
  [7n, 12n, 17n, 22n, 7n, 12n, 17n, 22n, 7n, 12n, 17n, 22n, 7n, 12n, 17n, 22n]

def md5.r2() -> List<&2, Nat>:
  [5n, 9n, 14n, 20n, 5n, 9n, 14n, 20n, 5n, 9n, 14n, 20n, 5n, 9n, 14n, 20n]

def md5.r3() -> List<&2, Nat>:
  [4n, 11n, 16n, 23n, 4n, 11n, 16n, 23n, 4n, 11n, 16n, 23n, 4n, 11n, 16n, 23n]

def md5.r4() -> List<&2, Nat>:
  [6n, 10n, 15n, 21n, 6n, 10n, 15n, 21n, 6n, 10n, 15n, 21n, 6n, 10n, 15n, 21n]

# the word of step i: i, (5i+1) mod 16, (3i+5) mod 16, 7i mod 16
def md5.g1() -> List<&2, Nat>:
  [0n, 1n, 2n, 3n, 4n, 5n, 6n, 7n, 8n, 9n, 10n, 11n, 12n, 13n, 14n, 15n]

def md5.g2() -> List<&2, Nat>:
  [1n, 6n, 11n, 0n, 5n, 10n, 15n, 4n, 9n, 14n, 3n, 8n, 13n, 2n, 7n, 12n]

def md5.g3() -> List<&2, Nat>:
  [5n, 8n, 11n, 14n, 1n, 4n, 7n, 10n, 13n, 0n, 3n, 6n, 9n, 12n, 15n, 2n]

def md5.g4() -> List<&2, Nat>:
  [0n, 7n, 14n, 5n, 12n, 3n, 10n, 1n, 8n, 15n, 6n, 13n, 4n, 11n, 2n, 9n]

# The functions
# -------------

def md5.fn(f: md5.Fn, +b: U32, +c: U32, +d: U32) -> U32:
  match f:
    case md5.F{}:
      U32.or(U32.and(b, c), U32.and(U32.not(b), d))
    case md5.G{}:
      U32.or(U32.and(b, d), U32.and(c, U32.not(d)))
    case md5.H{}:
      U32.xor(U32.xor(b, c), d)
    case md5.I{}:
      U32.xor(c, U32.or(b, U32.not(d)))

def md5.rotl(+x: U32, +n: Nat) -> U32:
  U32.or(U32.shln(x, n), U32.shrn(x, Nat.sub(32n, n)))

def md5.step.t(+b: U32, +c: U32, +d: U32, +t: U32, +r: Nat) -> md5.S:
  md5.S{d, (b + md5.rotl(t, r) : U32), b, c}

# One step: function f, constant k, shift r, word x. A takes D's place, D
# C's, C B's, and B becomes B + ((A + f(B, C, D) + k + x) <<< r).
def md5.step(s: md5.S, +f: md5.Fn, +k: U32, +r: Nat, +x: U32) -> md5.S:
  match s:
    case md5.S{a, +b, +c, +d}:
      md5.step.t(b, c, d, (a + md5.fn(f, b, c, d) + k + x : U32), r)

def md5.at(xs: List<&2, U32>, n: Nat) -> U32:
  match xs n:
    case Nil{} _:
      0
    case Con{x, t} 0n:
      x
    case Con{x, t} 1n+p:
      md5.at(t, p)

# a round: its sixteen steps
def md5.round(+f: md5.Fn, ks: List<&2, U32>, rs: List<&2, Nat>, gs: List<&2, Nat>, +ws: List<&2, U32>, s: md5.S) -> md5.S:
  match ks rs gs:
    case Con{+k, kt} Con{+r, rt} Con{+g, gt}:
      md5.round(f, kt, rt, gt, ws, md5.step(s, f, k, r, md5.at(ws, g)))
    case _ _ _:
      s

def md5.add(s: md5.S, t: md5.S) -> md5.S:
  match s t:
    case md5.S{a, b, c, d} md5.S{a2, b2, c2, d2}:
      md5.S{(a + a2 : U32), (b + b2 : U32), (c + c2 : U32), (d + d2 : U32)}

def md5.block.ws(+ws: List<&2, U32>, +st: md5.S) -> md5.S:
  md5.add(st,
    md5.round(md5.I{}, md5.k4(), md5.r4(), md5.g4(), ws,
      md5.round(md5.H{}, md5.k3(), md5.r3(), md5.g3(), ws,
        md5.round(md5.G{}, md5.k2(), md5.r2(), md5.g2(), ws,
          md5.round(md5.F{}, md5.k1(), md5.r1(), md5.g1(), ws, st)))))

# a block's 64 bytes as 16 little-endian words
def md5.words(bs: List<&2, U32>) -> List<&2, U32>:
  match bs:
    case Con{+a, Con{+b, Con{+c, Con{+d, t}}}}:
      U32.or(U32.or(U32.shln(d, 24n), U32.shln(c, 16n)), U32.or(U32.shln(b, 8n), a)) <> md5.words(t)
    case _:
      []

def md5.block(bs: List<&2, U32>, +st: md5.S) -> md5.S:
  md5.block.ws(md5.words(bs), st)

# Bytes fed in: blk the block so far (reversed), n its length
def md5.feed.at(full: Bool, blk: List<&2, U32>, +n: U32, +st: md5.S, more: List<&2, U32> -> U32 -> md5.S -> md5.S) -> md5.S:
  match full:
    case True{}:
      more([], 0, md5.block(List.reverse(&2, U32, blk), st))
    case False{}:
      more(blk, (n + 1 : U32), st)

def md5.feed(bs: List<&2, U32>, blk: List<&2, U32>, +n: U32, +st: md5.S) -> md5.S:
  match bs:
    case Nil{}:
      st
    case Con{+b, t}:
      md5.feed.at(U32.is_eq(n, 63), b <> blk, n, st, x => m => s => md5.feed(t, x, m, s))

# Padding: 0x80, zeros up to 8 bytes short of a block, the length in bits
# as 64 bits, little-endian (the length is taken below 2^32 bytes)
def md5.zeros(n: Nat) -> List<&2, U32>:
  match n:
    case 0n:
      []
    case 1n+p:
      0 <> md5.zeros(p)

def md5.le(+x: U32) -> List<&2, U32>:
  [U32.and(x, 255), U32.and(U32.shrn(x, 8n), 255), U32.and(U32.shrn(x, 16n), 255), U32.shrn(x, 24n)]

def md5.tail(+len: U32) -> List<&2, U32>:
  List.concat(&2, U32, [[128], md5.zeros(U32.to_nat(U32.mod((64 - U32.mod((len + 9 : U32), 64) : U32), 64))),
                        md5.le(U32.shln(len, 3n)), md5.le(U32.shrn(len, 29n))])

def md5.pad(+bs: List<&2, U32>) -> List<&2, U32>:
  List.append(&2, U32, bs, md5.tail(U32.from_nat(List.length(&2, U32, bs))))

def md5.out(s: md5.S) -> List<&2, U32>:
  match s:
    case md5.S{a, b, c, d}:
      List.concat(&2, U32, [md5.le(a), md5.le(b), md5.le(c), md5.le(d)])

# The digest
# ----------

# MD5 of the bytes: its 16 bytes (A, B, C, D, each little-endian)
def md5.digest(+bs: List<&2, U32>) -> List<&2, U32>:
  md5.out(md5.feed(md5.pad(bs), [], 0, md5.s0()))
