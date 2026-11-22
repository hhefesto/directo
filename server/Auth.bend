import Base
import ./Util.bend as U
import ../../bend-radix/Radix.bend as Rx

# Auth: the admin's password and the two session cookies (Auth.hs).
#
# What it means. A session is a token (a version-4 UUID's text, as
# Data.UUID.V4 makes one) kept in the database; a cookie carries it. The
# admin's cookie lasts a day and goes only to this site (SameSite=Strict);
# a customer's lasts 30 days and survives the top-level redirect back from
# the sign-in provider (Lax). Laws (LAWS.bend): the token a cookie set by
# `au.set` carries is read back by `au.token` from a Cookie header naming
# it among others; a UUID's text has the 8-4-4-4-12 shape, its version
# digit 4.
#
# The password: bcrypt, checked by bend-bcrypt (Main.bend runs the check in
# a process of its own). Auth.hs gives bcrypt the password as Char8.pack
# does: each character's low 8 bits; so does `au.pw.bytes`.
#
# Every def is prefixed `au.` (a program's defs share one namespace).

type au.Cookie is Data:
  au.Cookie{name: String, same: String, age: Nat}

def au.admin() -> au.Cookie:
  au.Cookie{"directo_admin", "Strict", 86400n}

# Lax, not Strict, so it survives the redirect back from the provider
def au.user() -> au.Cookie:
  au.Cookie{"directo_user", "Lax", 2592000n}

def au.cookie.name(c: au.Cookie) -> String:
  match c:
    case au.Cookie{n, s, a}:
      n

def au.secure(secure: Bool) -> String:
  match secure:
    case True{}:
      "; Secure"
    case False{}:
      ""

# A Set-Cookie header's value (setCookie)
def au.set(c: au.Cookie, secure: Bool, token: String) -> String:
  match c:
    case au.Cookie{n, s, a}:
      n ++ "=" ++ token ++ "; Path=/; HttpOnly; SameSite=" ++ s ++ "; Max-Age=" ++ Nat.show(a) ++ au.secure(secure)

# the cookie gone (clearCookie)
def au.clear(c: au.Cookie, secure: Bool) -> String:
  match c:
    case au.Cookie{n, s, a}:
      au.set(au.Cookie{n, s, 0n}, secure, "deleted")

# The session token a Cookie header carries (cookieToken)
def au.token(c: au.Cookie, +header: String) -> Maybe<&2, String>:
  U.ut.lookup(U.ut.kvs(";", header), au.cookie.name(c))

def au.token.m(c: au.Cookie, m: Maybe<&2, String>) -> Maybe<&2, String>:
  match m:
    case None{}:
      None{}
    case Some{+h}:
      au.token(c, h)

# A version-4 UUID from 16 random bytes: byte 6's high nibble 4, byte 8's
# two high bits 10; its text the bytes in hex, 8-4-4-4-12.
def au.uuid.fix(bs: List<&2, U32>, +i: Nat) -> List<&2, U32>:
  match bs:
    case Nil{}:
      []
    case Con{+b, rest}:
      Bool.pick(U32, Nat.is_eq(i, 6n), U32.or(U32.and(b, 15), 64), Bool.pick(U32, Nat.is_eq(i, 8n), U32.or(U32.and(b, 63), 128), b))
        <> au.uuid.fix(rest, Nat.add(i, 1n))

def au.uuid.text(+h: String) -> String:
  String.take(h, 8n) ++ "-" ++ String.take(String.drop(h, 8n), 4n) ++ "-" ++ String.take(String.drop(h, 12n), 4n) ++ "-"
    ++ String.take(String.drop(h, 16n), 4n) ++ "-" ++ String.drop(h, 20n)

def au.uuid(bs: List<&2, U32>) -> String:
  au.uuid.text(Rx.rx.hex(au.uuid.fix(List.take(&2, U32, bs, 16n), 0n)))

# The password's bytes as Auth.hs gives them to bcrypt (Char8.pack: each
# code point's low 8 bits)
def au.pw.bytes(s: String) -> List<&2, U32>:
  match s:
    case SNil{}:
      []
    case SCon{Chr{c}, rest}:
      U32.and(c, 255) <> au.pw.bytes(rest)

# the hash file's first line (Auth.hs: takeWhile (/= '\n'))
def au.line1(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      Bool.pick(String, U32.is_eq(c, 10), "", SCon{Chr{c}, au.line1(t)})

# bcrypt of "directo", for development only (production loads the agenix
# hash)
def au.dev.hash() -> String:
  "$2y$12$8Fw/.JkkuhQNEN7xrWb2nuPfI2cher80HNMRmfpiYNasbFQppl1aK"
