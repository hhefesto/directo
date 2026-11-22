import Base
import ./Util.bend as U
import ./Http.bend as H
import ../../bend-json/Json.bend as J
import ../../bend-wire/Wire.bend as W
import ../../bend-radix/Radix.bend as Rx
import ../../bend-text/Text.bend as X

# OAuth: customers' sign-in with a provider, OAuth 2 / OpenID Connect's
# authorization-code flow (OAuth.hs). Google is the one provider today: it
# is enabled when DIRECTO_GOOGLE_CLIENT_ID and _SECRET are both set; one
# more is one more `oa.Prov`.
#
# What it means. A sign-in is a state the backend made (a version-4 UUID,
# good for ten minutes and once: `oa.consume` answers whether it was among
# the live ones, and forgets it and every one past its time), the provider's
# authorize URL with it, and back from the provider a code, exchanged at its
# token endpoint for an id_token whose claims (sub, email, name) name the
# customer. The id_token arrives over TLS straight from the provider, so its
# payload is read without checking its signature (as OAuth.hs does: the
# standard shortcut for a confidential client's code flow).
#
# The states themselves are kept by Main.bend's keeper; here, what a set of
# them becomes.
#
# Every def is prefixed `oa.` (a program's defs share one namespace).

type oa.Prov is Data:
  oa.Prov{name: String, auth: String, token: String, scope: String, id: String, secret: String}

def oa.google.at(ok: Bool, id: String, secret: String) -> List<&2, oa.Prov>:
  match ok:
    case True{}:
      [oa.Prov{"google", "https://accounts.google.com/o/oauth2/v2/auth", "https://oauth2.googleapis.com/token", "openid email profile", id, secret}]
    case False{}:
      []

# Google, if both its client id and secret are set and not empty
def oa.google(+id: String, +secret: String) -> List<&2, oa.Prov>:
  oa.google.at(Bool.not(String.is_empty(id)) && Bool.not(String.is_empty(secret)), id, secret)

def oa.name(p: oa.Prov) -> String:
  match p:
    case oa.Prov{n, a, t, s, i, x}:
      n

def oa.names(ps: List<&2, oa.Prov>) -> List<&2, String>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      oa.name(p) <> oa.names(rest)

def oa.find.at(hit: Bool, p: oa.Prov, more: Unit -> Maybe<&2, oa.Prov>) -> Maybe<&2, oa.Prov>:
  match hit:
    case True{}:
      Some{p}
    case False{}:
      more(Unit{})

# the provider of this name, if enabled (lookupProvider)
def oa.find(ps: List<&2, oa.Prov>, +n: String) -> Maybe<&2, oa.Prov>:
  match ps:
    case Nil{}:
      None{}
    case Con{+p, rest}:
      oa.find.at(String.eq(oa.name(p), n), p, u => oa.find(rest, n))

def oa.redirect(+base: String, +p: oa.Prov) -> String:
  base ++ "/api/auth/" ++ oa.name(p) ++ "/callback"

# The authorize URL for a state (authorizeUrl)
def oa.authorize(+base: String, p: oa.Prov, +state: String) -> String:
  match p:
    case oa.Prov{+n, a, t, s, +i, x}:
      a ++ "?" ++ U.ut.form([U.ut.KV{"client_id", i}, U.ut.KV{"redirect_uri", oa.redirect(base, oa.Prov{n, "", "", "", i, ""})},
        U.ut.KV{"response_type", "code"}, U.ut.KV{"scope", s}, U.ut.KV{"state", state}])

# The states
# ----------

# a state and until when (ms of the backend's clock) it is good
type oa.St is Data:
  oa.St{state: String, until: Nat}

# what is left of the states once one is used, and whether it was live
type oa.Took is Data:
  oa.Took{left: List<&2, oa.St>, ok: Bool}

def oa.keep.at(live: Bool, same: Bool, s: oa.St, left: List<&2, oa.St>, ok: Bool) -> oa.Took:
  match live same:
    case True{} True{}:
      oa.Took{left, True{}}
    case True{} False{}:
      oa.Took{s <> left, ok}
    case False{} x:
      oa.Took{left, ok}

def oa.keep(+st: String, +now: Nat, s: oa.St, t: oa.Took) -> oa.Took:
  match s t:
    case oa.St{+x, +u} oa.Took{left, ok}:
      oa.keep.at(Nat.is_gt(u, now), String.eq(x, st), oa.St{x, u}, left, ok)

# A state used (consumeState): the live ones without it, and whether it
# was one of them
def oa.consume(ss: List<&2, oa.St>, +st: String, +now: Nat) -> oa.Took:
  match ss:
    case Nil{}:
      oa.Took{[], False{}}
    case Con{s, rest}:
      oa.keep(st, now, s, oa.consume(rest, st, now))

# a new state, good for ten minutes
def oa.add(ss: List<&2, oa.St>, +st: String, +now: Nat) -> List<&2, oa.St>:
  oa.St{st, Nat.add(now, 600000n)} <> ss

# The id_token
# ------------

type oa.Claims is Data:
  oa.Claims{sub: String, email: String, name: String}

def oa.second(ps: List<&2, String>) -> Maybe<&2, String>:
  match ps:
    case Con{a, Con{b, rest}}:
      Some{b}
    case x:
      None{}

def oa.bytes.json(m: Maybe<&2, List<&2, U32>>) -> Maybe<&2, J.js.Json>:
  match m:
    case None{}:
      None{}
    case Some{bs}:
      J.js.parse(W.wr.utf8(bs))

def oa.seg.json(m: Maybe<&2, String>) -> Maybe<&2, J.js.Json>:
  match m:
    case None{}:
      None{}
    case Some{s}:
      oa.bytes.json(Rx.rx.unb64(s))

# a JWT's payload, read as JSON, its signature not checked (jwtPayload)
def oa.payload(+jwt: String) -> Maybe<&2, J.js.Json>:
  oa.seg.json(oa.second(X.tx.split.on(".", jwt)))

def oa.claims.of(sub: Maybe<&2, String>, email: Maybe<&2, String>, name: Maybe<&2, String>) -> Maybe<&2, oa.Claims>:
  match sub email:
    case Some{s} Some{+e}:
      Some{oa.Claims{s, e, Maybe.default(&2, String, name, e)}}
    case x y:
      None{}

def oa.claims.m(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, oa.Claims>:
  oa.claims.of(U.ut.str("sub", m), U.ut.str("email", m), U.ut.str("name", m))

def oa.token.of(m: Maybe<&2, String>) -> Maybe<&2, oa.Claims>:
  match m:
    case None{}:
      None{}
    case Some{+t}:
      oa.claims.m(oa.payload(t))

# The token endpoint's answer read: the id_token's claims (sub and email
# wanted; name, else the email)
def oa.claims(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, oa.Claims>:
  oa.token.of(U.ut.str("id_token", m))

def oa.claims.got(r: Result<&2, &2, String, Maybe<&2, J.js.Json>>) -> Result<&2, &2, String, Maybe<&2, oa.Claims>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{m}:
      Done{oa.claims(m)}

# The code exchanged for the id_token (exchangeCode)
def oa.exchange(+curl: String, +base: String, p: oa.Prov, +code: String) -> IO(Result<&2, &2, String, Maybe<&2, oa.Claims>>):
  match p:
    case oa.Prov{+n, a, t, s, +i, x}:
      IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, oa.Claims>>,
        H.ht.json(curl, H.ht.Req{"POST", t, [W.wr.H{"Content-Type", "application/x-www-form-urlencoded"}],
          Some{U.ut.form([U.ut.KV{"code", code}, U.ut.KV{"client_id", i}, U.ut.KV{"client_secret", x},
            U.ut.KV{"redirect_uri", oa.redirect(base, oa.Prov{n, "", "", "", i, ""})}, U.ut.KV{"grant_type", "authorization_code"}])}}),
        r => IO.pure(Result<&2, &2, String, Maybe<&2, oa.Claims>>, oa.claims.got(r)))
