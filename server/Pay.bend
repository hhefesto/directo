import Base
import ./Util.bend as U
import ./Http.bend as H
import ../shared/Types.bend as T
import ../../bend-json/Json.bend as J
import ../../bend-wire/Wire.bend as W

# Pay: the two payment providers (MercadoPago.hs, Stripe.hs): what the
# backend asks each, and how it checks what each tells it. The asking is
# Http.bend's (curl); everything else here is pure.
#
# Mercado Pago, Checkout Pro: a preference (the order's lines, where to come
# back to, where to notify) answers a hosted checkout's URL; a payment is
# looked up by its id, or the newest one by the order's reference. Its
# webhook's x-signature is "ts=<ts>,v1=<hex>", the HMAC-SHA-256 of
# "id:<data.id>;request-id:<x-request-id>;ts:<ts>;" under the webhook
# secret.
#
# Stripe, hosted Checkout: a session (the lines in MXN centavos, which is
# the unit here) answers its URL; a session's payment_status is looked up.
# Its webhook's Stripe-Signature is "t=<ts>,v1=<hex>[,v1=..]", the
# HMAC-SHA-256 of "<ts>.<raw body>".
#
# With no secret set, every signature verifies (the providers' APIs stay the
# source of truth); with no key or token, a provider is not enabled and asks
# nothing.
#
# `api`, where each provider's API is, is https://api.mercadopago.com and
# https://api.stripe.com unless DIRECTO_MP_API or DIRECTO_STRIPE_API says
# otherwise (for tests against a provider standing in for it).
#
# Every def is prefixed `mp.` or `sp.` (a program's defs share one
# namespace).

type mp.Cfg is Data:
  mp.Cfg{token: Maybe<&2, String>, secret: Maybe<&2, String>, base: String, api: String}

type sp.Cfg is Data:
  sp.Cfg{key: Maybe<&2, String>, secret: Maybe<&2, String>, base: String, api: String}

# an answer of two texts (an id and a URL; a reference and a state)
type mp.Two is Data:
  mp.Two{a: String, b: String}

def mp.two(a: Maybe<&2, String>, b: Maybe<&2, String>) -> Maybe<&2, mp.Two>:
  match a b:
    case Some{x} Some{y}:
      Some{mp.Two{x, y}}
    case x y:
      None{}

def mp.enabled(c: mp.Cfg) -> Bool:
  match c:
    case mp.Cfg{t, s, b, a}:
      Maybe.is_some(&2, String, t)

def sp.enabled(c: sp.Cfg) -> Bool:
  match c:
    case sp.Cfg{k, s, b, a}:
      Maybe.is_some(&2, String, k)

def mp.res.of(r: Result<&2, &2, String, Maybe<&2, J.js.Json>>, f: Maybe<&2, J.js.Json> -> Maybe<&2, mp.Two>) -> Result<&2, &2, String, Maybe<&2, mp.Two>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{m}:
      Done{f(m)}

# Mercado Pago
# ------------

def mp.call.with(+curl: String, +url: String, t: Maybe<&2, String>, b: Maybe<&2, J.js.Json>) -> IO(Result<&2, &2, String, Maybe<&2, J.js.Json>>):
  match t b:
    case None{} x:
      IO.pure(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Done{None{}})
    case Some{tok} None{}:
      H.ht.json(curl, H.ht.Req{"GET", url, [W.wr.H{"Authorization", "Bearer " ++ tok}, W.wr.H{"Content-Type", "application/json"}], None{}})
    case Some{tok} Some{j}:
      H.ht.json(curl, H.ht.Req{"POST", url, [W.wr.H{"Authorization", "Bearer " ++ tok}, W.wr.H{"Content-Type", "application/json"}], Some{J.js.show(j)}})

def mp.token(c: mp.Cfg) -> Maybe<&2, String>:
  match c:
    case mp.Cfg{t, s, b, a}:
      t

def mp.api(c: mp.Cfg) -> String:
  match c:
    case mp.Cfg{t, s, b, a}:
      a

def mp.base(c: mp.Cfg) -> String:
  match c:
    case mp.Cfg{t, s, b, a}:
      b

# GET (no body) or POST (a JSON body) with the access token; nothing asked
# when Mercado Pago is not enabled
def mp.call(+curl: String, +cfg: mp.Cfg, +path: String, b: Maybe<&2, J.js.Json>) -> IO(Result<&2, &2, String, Maybe<&2, J.js.Json>>):
  mp.call.with(curl, mp.api(cfg) ++ path, mp.token(cfg), b)

# centavos as the Double Haskell writes for cents / 100: the pesos, a
# point, the centavos without their trailing zero but one digit at least
def mp.pesos(+c: Nat) -> String:
  Nat.show(Nat.div(c, 100n)) ++ "." ++ Bool.pick(String, Nat.is_eq(Nat.mod(Nat.mod(c, 100n), 10n), 0n),
    Nat.show(Nat.div(Nat.mod(c, 100n), 10n)), T.ty.pad2(Nat.show(Nat.mod(c, 100n))))

def mp.num(+s: String) -> J.js.Json:
  Maybe.default(&2, J.js.Json, J.js.parse(s), J.js.Null{})

def mp.item(l: T.ty.Line) -> J.js.Json:
  match l:
    case T.ty.Line{n, s, q, p, w}:
      J.js.Obj{["currency_id", "quantity", "title", "unit_price"], [J.js.Str{"MXN"}, J.js.nat(q), J.js.Str{n}, mp.num(mp.pesos(p))]}

def mp.items(ls: List<&2, T.ty.Line>) -> List<&2, J.js.Json>:
  match ls:
    case Nil{}:
      []
    case Con{l, rest}:
      mp.item(l) <> mp.items(rest)

def mp.back(+base: String, +st: String, +ref: String) -> J.js.Json:
  J.js.Str{base ++ "/#/pago/" ++ st ++ "?ref=" ++ ref}

# The preference's body, as aeson writes `object [...]` (keys in order)
def mp.preference.body(+base: String, +ref: String, ls: List<&2, T.ty.Line>) -> J.js.Json:
  J.js.Obj{["auto_return", "back_urls", "external_reference", "items", "notification_url"],
    [J.js.Str{"approved"},
     J.js.Obj{["failure", "pending", "success"], [mp.back(base, "error", ref), mp.back(base, "pendiente", ref), mp.back(base, "exito", ref)]},
     J.js.Str{ref}, J.js.Arr{mp.items(ls)}, J.js.Str{base ++ "/api/webhooks/mercadopago"}]}

def mp.pref.of.m(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, mp.Two>:
  mp.two(U.ut.str("id", m), U.ut.str("init_point", m))

# A Checkout Pro preference for the order: (its id, its init point)
def mp.preference(+curl: String, +cfg: mp.Cfg, +ref: String, ls: List<&2, T.ty.Line>) -> IO(Result<&2, &2, String, Maybe<&2, mp.Two>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, mp.Two>>,
    mp.call(curl, cfg, "/checkout/preferences", Some{mp.preference.body(mp.base(cfg), ref, ls)}),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, mp.Two>>, mp.res.of(r, m => mp.pref.of.m(m))))

def mp.pay.of(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, mp.Two>:
  mp.two(U.ut.str("external_reference", m), U.ut.str("status", m))

# A payment by its id: (its order's reference, its status)
def mp.payment(+curl: String, +cfg: mp.Cfg, +pid: String) -> IO(Result<&2, &2, String, Maybe<&2, mp.Two>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, mp.Two>>,
    mp.call(curl, cfg, "/v1/payments/" ++ pid, None{}),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, mp.Two>>, mp.res.of(r, m => mp.pay.of(m))))

def mp.first(m: Maybe<&2, J.js.Json>) -> Maybe<&2, J.js.Json>:
  match m:
    case Some{J.js.Arr{Con{x, rest}}}:
      Some{x}
    case y:
      None{}

def mp.found.of(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, mp.Two>:
  mp.two(U.ut.id("id", mp.first(U.ut.field("results", m))), U.ut.str("status", mp.first(U.ut.field("results", m))))

# The newest payment of an order: (its id, its status)
def mp.search(+curl: String, +cfg: mp.Cfg, +ref: String) -> IO(Result<&2, &2, String, Maybe<&2, mp.Two>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, mp.Two>>,
    mp.call(curl, cfg, "/v1/payments/search?sort=date_created&criteria=desc&external_reference=" ++ ref, None{}),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, mp.Two>>, mp.res.of(r, m => mp.found.of(m))))

def mp.rid(m: Maybe<&2, String>) -> String:
  match m:
    case None{}:
      ""
    case Some{r}:
      "request-id:" ++ r ++ ";"

# what Mercado Pago signs for a notification
def mp.manifest(+data: String, rid: Maybe<&2, String>, +ts: String) -> String:
  "id:" ++ String.to_lower(data) ++ ";" ++ mp.rid(rid) ++ "ts:" ++ ts ++ ";"

def mp.verify.got(+secret: String, +data: String, rid: Maybe<&2, String>, ts: Maybe<&2, String>, v1: Maybe<&2, String>) -> Bool:
  match ts v1:
    case Some{+t} Some{v}:
      U.ut.same(W.wr.utf8.of(U.ut.hmac.hex(secret, W.wr.utf8.of(mp.manifest(data, rid, t)))), W.wr.utf8.of(String.to_lower(v)))
    case x y:
      False{}

def mp.verify.parts(+secret: String, +data: String, rid: Maybe<&2, String>, +kvs: List<&2, U.ut.KV>) -> Bool:
  mp.verify.got(secret, data, rid, U.ut.lookup(kvs, "ts"), U.ut.lookup(kvs, "v1"))

def mp.verify.sig(+secret: String, +data: String, rid: Maybe<&2, String>, sig: Maybe<&2, String>) -> Bool:
  match sig:
    case None{}:
      False{}
    case Some{+s}:
      mp.verify.parts(secret, data, rid, U.ut.kvs(",", s))

# Mercado Pago's x-signature checked (verifySignature)
def mp.verify(c: mp.Cfg, sig: Maybe<&2, String>, rid: Maybe<&2, String>, +data: String) -> Bool:
  match c:
    case mp.Cfg{t, None{}, b, a}:
      True{}
    case mp.Cfg{t, Some{+secret}, b, a}:
      mp.verify.sig(secret, data, rid, sig)

# Stripe
# ------

def sp.key(c: sp.Cfg) -> Maybe<&2, String>:
  match c:
    case sp.Cfg{k, s, b, a}:
      k

def sp.api(c: sp.Cfg) -> String:
  match c:
    case sp.Cfg{k, s, b, a}:
      a

def sp.base(c: sp.Cfg) -> String:
  match c:
    case sp.Cfg{k, s, b, a}:
      b

def sp.call.with(+curl: String, +url: String, k: Maybe<&2, String>, ps: List<&2, U.ut.KV>) -> IO(Result<&2, &2, String, Maybe<&2, J.js.Json>>):
  match k ps:
    case None{} x:
      IO.pure(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Done{None{}})
    case Some{key} Nil{}:
      H.ht.json(curl, H.ht.Req{"GET", url, [W.wr.H{"Authorization", "Bearer " ++ key}], None{}})
    case Some{key} Con{p, rest}:
      H.ht.json(curl, H.ht.Req{"POST", url, [W.wr.H{"Authorization", "Bearer " ++ key}, W.wr.H{"Content-Type", "application/x-www-form-urlencoded"}],
        Some{U.ut.form(Con{p, rest})}})

# Stripe's API is form-encoded; no parameters means GET
def sp.call(+curl: String, +cfg: sp.Cfg, +path: String, ps: List<&2, U.ut.KV>) -> IO(Result<&2, &2, String, Maybe<&2, J.js.Json>>):
  sp.call.with(curl, sp.api(cfg) ++ path, sp.key(cfg), ps)

def sp.line(+i: Nat, l: T.ty.Line) -> List<&2, U.ut.KV>:
  match l:
    case T.ty.Line{n, s, q, p, w}:
      [U.ut.KV{"line_items[" ++ Nat.show(i) ++ "][price_data][currency]", "mxn"},
       U.ut.KV{"line_items[" ++ Nat.show(i) ++ "][price_data][product_data][name]", n},
       U.ut.KV{"line_items[" ++ Nat.show(i) ++ "][price_data][unit_amount]", Nat.show(p)},
       U.ut.KV{"line_items[" ++ Nat.show(i) ++ "][quantity]", Nat.show(q)}]

def sp.lines(ls: List<&2, T.ty.Line>, +i: Nat) -> List<&2, U.ut.KV>:
  match ls:
    case Nil{}:
      []
    case Con{l, rest}:
      List.append(&2, U.ut.KV, sp.line(i, l), sp.lines(rest, Nat.add(i, 1n)))

# the session's parameters, in Stripe.hs's order
def sp.session.params(+base: String, +ref: String, ls: List<&2, T.ty.Line>) -> List<&2, U.ut.KV>:
  List.append(&2, U.ut.KV,
    [U.ut.KV{"mode", "payment"}, U.ut.KV{"client_reference_id", ref},
     U.ut.KV{"success_url", base ++ "/#/pago/exito?ref=" ++ ref}, U.ut.KV{"cancel_url", base ++ "/#/pago/error?ref=" ++ ref}],
    sp.lines(ls, 0n))

def sp.sess.of(+m: Maybe<&2, J.js.Json>) -> Maybe<&2, mp.Two>:
  mp.two(U.ut.str("id", m), U.ut.str("url", m))

# A hosted Checkout Session: (its id, its URL)
def sp.session(+curl: String, +cfg: sp.Cfg, +ref: String, ls: List<&2, T.ty.Line>) -> IO(Result<&2, &2, String, Maybe<&2, mp.Two>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, mp.Two>>,
    sp.call(curl, cfg, "/v1/checkout/sessions", sp.session.params(sp.base(cfg), ref, ls)),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, mp.Two>>, mp.res.of(r, m => sp.sess.of(m))))

def sp.status.of(r: Result<&2, &2, String, Maybe<&2, J.js.Json>>) -> Result<&2, &2, String, Maybe<&2, String>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{m}:
      Done{U.ut.str("payment_status", m)}

# A session's payment_status ("paid", "unpaid", "no_payment_required")
def sp.status(+curl: String, +cfg: sp.Cfg, +sid: String) -> IO(Result<&2, &2, String, Maybe<&2, String>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, J.js.Json>>, Result<&2, &2, String, Maybe<&2, String>>,
    sp.call(curl, cfg, "/v1/checkout/sessions/" ++ sid, []),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, String>>, sp.status.of(r)))

def sp.any(+digest: List<&2, U32>, vs: List<&2, String>) -> Bool:
  match vs:
    case Nil{}:
      False{}
    case Con{v, rest}:
      U.ut.same(digest, W.wr.utf8.of(String.to_lower(v))) || sp.any(digest, rest)

def sp.verify.ts(+secret: String, +body: List<&2, U32>, ts: Maybe<&2, String>, vs: List<&2, String>) -> Bool:
  match ts:
    case None{}:
      False{}
    case Some{t}:
      sp.any(W.wr.utf8.of(U.ut.hmac.hex(secret, List.append(&2, U32, W.wr.utf8.of(t ++ "."), body))), vs)

def sp.verify.parts(+secret: String, +body: List<&2, U32>, +kvs: List<&2, U.ut.KV>) -> Bool:
  sp.verify.ts(secret, body, U.ut.lookup(kvs, "t"), U.ut.all(kvs, "v1"))

def sp.verify.sig(+secret: String, +body: List<&2, U32>, sig: Maybe<&2, String>) -> Bool:
  match sig:
    case None{}:
      False{}
    case Some{+s}:
      sp.verify.parts(secret, body, U.ut.kvs(",", s))

# Stripe's Stripe-Signature checked over the raw body (verifySignature)
def sp.verify(c: sp.Cfg, sig: Maybe<&2, String>, +body: List<&2, U32>) -> Bool:
  match c:
    case sp.Cfg{k, None{}, b, a}:
      True{}
    case sp.Cfg{k, Some{+secret}, b, a}:
      sp.verify.sig(secret, body, sig)
