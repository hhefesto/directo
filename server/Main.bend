import Base
import ./Pg.bend as P
import ./Db.bend as D
import ./Api.bend as A
import ./Auth.bend as Au
import ./Util.bend as U
import ./OAuth.bend as O
import ./Pay.bend as Py
import ./Conn.bend as Cn
import ./Req.bend as Q
import ../shared/Types.bend as T
import ../shared/Int.bend as I
import ../../bend-route/Route.bend as R
import ../../bend-wire/Wire.bend as W
import ../../bend-wire/Serve.bend as Sv
import ../../bend-json/Json.bend as J
import ../../bend-json/Codec.bend as C
import ../../bend-entropy/Entropy.bend as E
import ../../bend-bcrypt/Bcrypt.bend as Bc

# directo's backend in Bend: the shell (IO) around the pure parts, as
# backend/app/Main.hs and backend/src/Api.hs are around Db.hs and the rest.
#
# Each connection is a computation of its own (bend-wire's Serve); a request
# is read by the API (Api.bend, bend-route) and answered by its handler here,
# each handler the one Api.hs has for that route, step by step. A handler
# runs in `sv.H`, servant's Handler: IO that may stop early with a reply
# (servant's throwError), its database and HTTPS calls failing as a 500
# (an exception escaping a Servant handler: warp's "Something went wrong").
#
# What the backend keeps of its own is OAuth.hs's MVar'd map of pending
# sign-in states; here one computation, the keeper (`sv.own`), holds them
# and runs the jobs sent to it one at a time.
#
# Settings, from the environment, as Main.hs reads them: DATABASE_URL,
# DIRECTO_PORT (3002), DIRECTO_PUBLIC_BASE_URL (http://localhost),
# DIRECTO_COOKIE_SECURE ("1": Secure cookies), the admin's hash
# (DIRECTO_ADMIN_PASSWORD_HASH_FILE, else DIRECTO_ADMIN_PASSWORD_HASH, else
# the development hash), MERCADOPAGO_ACCESS_TOKEN and _WEBHOOK_SECRET,
# STRIPE_SECRET_KEY and _WEBHOOK_SECRET, DIRECTO_GOOGLE_CLIENT_ID and
# _SECRET. Bend's own: DIRECTO_HOST (127.0.0.1: the address it binds; warp
# binds every one), DIRECTO_PSQL and DIRECTO_CURL (the programs, psql and
# curl from PATH), DIRECTO_MP_API and DIRECTO_STRIPE_API (the providers'
# APIs, for tests), PGPASSFILE (where the database password goes, if
# DATABASE_URL has one: Hs.bend).
#
# Every def is prefixed `sv.` (a program's defs share one namespace).

type sv.Cfg is Data:
  sv.Cfg{pg: P.pg.Cfg, curl: String, base: String, secure: Bool, hash: String, mp: Py.mp.Cfg, sp: Py.sp.Cfg, provs: List<&2, O.oa.Prov>}

# a job for the keeper: the pending states, changed
def sv.Job() -> Type:
  List<&2, O.oa.St> -> IO(List<&2, O.oa.St>)

type sv.Env is Data:
  sv.Env{cfg: sv.Cfg, jobs: Chan(sv.Job())}

def sv.pg(e: sv.Env) -> P.pg.Cfg:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      pg

def sv.curl(e: sv.Env) -> String:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      cu

def sv.base(e: sv.Env) -> String:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      b

def sv.secure(e: sv.Env) -> Bool:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      s

def sv.hash(e: sv.Env) -> String:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      h

def sv.mp(e: sv.Env) -> Py.mp.Cfg:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      m

def sv.sp(e: sv.Env) -> Py.sp.Cfg:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      st

def sv.provs(e: sv.Env) -> List<&2, O.oa.Prov>:
  match e:
    case sv.Env{sv.Cfg{pg, cu, b, s, h, m, st, ps}, j}:
      ps

def sv.jobs(e: sv.Env) -> Chan(sv.Job()):
  match e:
    case sv.Env{c, j}:
      j

# The handler monad (servant's Handler)
# -------------------------------------
#
# `sv.H(A, B)`: IO that answers a B, or stops with the route's reply (a
# reply whose value is an A).

def sv.H(-A: Data, -B: Data) -> Type:
  IO(Result<&2, &2, R.rt.Reply<A>, B>)

def sv.H.go(-A: Data, -B: Data, -Z: Data, r: Result<&2, &2, R.rt.Reply<A>, B>, f: B -> sv.H(A, Z)) -> sv.H(A, Z):
  match r:
    case Fail{e}:
      IO.pure(Result<&2, &2, R.rt.Reply<A>, Z>, Fail{e})
    case Done{x}:
      f(x)

def sv.H.bind(-A: Data, -B: Data, -Z: Data, m: sv.H(A, B), f: B -> sv.H(A, Z)) -> sv.H(A, Z):
  IO.bind(Result<&2, &2, R.rt.Reply<A>, B>, Result<&2, &2, R.rt.Reply<A>, Z>, m, r => sv.H.go(A, B, Z, r, f))

def sv.H.pure(-A: Data, -B: Data, x: B) -> sv.H(A, B):
  IO.pure(Result<&2, &2, R.rt.Reply<A>, B>, Done{x})

# an effect that does not fail
def sv.io(-A: Data, -B: Data, io: IO(B)) -> sv.H(A, B):
  IO.bind(B, Result<&2, &2, R.rt.Reply<A>, B>, io, x => IO.pure(Result<&2, &2, R.rt.Reply<A>, B>, Done{x}))

# stop with this reply (throwError)
def sv.stop(-A: Data, -B: Data, r: R.rt.Reply<A>) -> sv.H(A, B):
  IO.pure(Result<&2, &2, R.rt.Reply<A>, B>, Fail{r})

def sv.json() -> W.wr.H:
  W.wr.H{"Content-Type", "application/json;charset=utf-8"}

# the reply to an exception: warp's 500
def sv.e500(-A: Data) -> R.rt.Reply<A>:
  R.rt.Err{500, [W.wr.H{"Content-Type", "text/plain; charset=utf-8"}], "Something went wrong"}

def sv.q.got(-A: Data, -B: Data, r: Result<&2, &2, String, B>) -> sv.H(A, B):
  match r:
    case Fail{e}:
      do IO<Result<&2, &2, R.rt.Reply<A>, B>>:
        IO.print_err("directo-backend: " ++ e)
        return Fail{sv.e500(A)}
    case Done{x}:
      IO.pure(Result<&2, &2, R.rt.Reply<A>, B>, Done{x})

# a database or HTTPS call: its failure a 500 (and a line on stderr)
def sv.q(-A: Data, -B: Data, io: IO(Result<&2, &2, String, B>)) -> sv.H(A, B):
  IO.bind(Result<&2, &2, String, B>, Result<&2, &2, R.rt.Reply<A>, B>, io, r => sv.q.got(A, B, r))

def sv.skip(-A: Data) -> sv.H(A, Unit):
  sv.H.pure(A, Unit, Unit{})

# `when`
def sv.when(-A: Data, b: Bool, act: Unit -> sv.H(A, Unit)) -> sv.H(A, Unit):
  match b:
    case True{}:
      act(Unit{})
    case False{}:
      sv.skip(A)

# `for_` over a Maybe
def sv.for(-A: Data, -X: Data, m: Maybe<&2, X>, act: X -> sv.H(A, Unit)) -> sv.H(A, Unit):
  match m:
    case None{}:
      sv.skip(A)
    case Some{x}:
      act(x)

# `maybe (throwError e) pure`
def sv.or(-A: Data, -X: Data, m: Maybe<&2, X>, e: R.rt.Reply<A>) -> sv.H(A, X):
  match m:
    case None{}:
      sv.stop(A, X, e)
    case Some{x}:
      sv.H.pure(A, X, x)

def sv.end(-A: Data, r: Result<&2, &2, R.rt.Reply<A>, R.rt.Reply<A>>) -> R.rt.Reply<A>:
  match r:
    case Fail{x}:
      x
    case Done{x}:
      x

# a handler run: its reply
def sv.run(-A: Data, h: sv.H(A, R.rt.Reply<A>)) -> IO(R.rt.Reply<A>):
  IO.bind(Result<&2, &2, R.rt.Reply<A>, R.rt.Reply<A>>, R.rt.Reply<A>, h, r => IO.pure(R.rt.Reply<A>, sv.end(A, r)))

# Replies
# -------

def sv.ok(-A: Data, v: A) -> R.rt.Reply<A>:
  R.rt.Ok{[], v}

# servant's NoContent: 200, JSON's media type, no body
def sv.nc(-A: Data, hs: List<&2, W.wr.H>) -> R.rt.Reply<A>:
  R.rt.Err{200, sv.json() <> hs, ""}

# throwError with no body (err401, err404)
def sv.no(-A: Data, +st: U32) -> R.rt.Reply<A>:
  R.rt.Err{st, [], ""}

# throwError with an errBody: Api.hs writes it as a ByteString literal,
# each character's low 8 bits (so "contraseña" goes out in Latin-1); the
# mark tells `sv.out` to write it so
def sv.say(-A: Data, +st: U32, body: String) -> R.rt.Reply<A>:
  R.rt.Err{st, [W.wr.H{"x-directo-latin1", "1"}], body}

# a redirect (Verb 'GET 302 '[JSON]): the Location, then the headers given
def sv.redirect(-A: Data, +loc: String, hs: List<&2, W.wr.H>) -> R.rt.Reply<A>:
  R.rt.Err{302, sv.json() <> (W.wr.H{"Location", loc} <> hs), ""}

def sv.marked(hs: List<&2, W.wr.H>) -> Bool:
  match hs:
    case Nil{}:
      False{}
    case Con{W.wr.H{+n, v}, rest}:
      String.eq(n, "x-directo-latin1") || sv.marked(rest)

def sv.unmark.at(drop: Bool, h: W.wr.H, t: List<&2, W.wr.H>) -> List<&2, W.wr.H>:
  match drop:
    case True{}:
      t
    case False{}:
      h <> t

def sv.unmark(hs: List<&2, W.wr.H>) -> List<&2, W.wr.H>:
  match hs:
    case Nil{}:
      []
    case Con{W.wr.H{+n, v}, rest}:
      sv.unmark.at(String.eq(n, "x-directo-latin1"), W.wr.H{n, v}, sv.unmark(rest))

def sv.out.at(m: Bool, +st: U32, +hs: List<&2, W.wr.H>, b: W.wr.Body) -> W.wr.Resp:
  match m b:
    case True{} W.wr.Text{s}:
      W.wr.Resp{st, sv.unmark(hs), W.wr.Bytes{Au.au.pw.bytes(s)}}
    case x y:
      W.wr.Resp{st, hs, y}

# a response as it goes out (a marked body in Latin-1)
def sv.out(r: W.wr.Resp) -> W.wr.Resp:
  match r:
    case W.wr.Resp{+st, +hs, b}:
      sv.out.at(sv.marked(hs), st, hs, b)

# The keeper (the pending sign-in states)
# ---------------------------------------

def sv.own.got(j: Maybe<&1, sv.Job()>, ss: List<&2, O.oa.St>, more: List<&2, O.oa.St> -> IO(Unit)) -> IO(Unit):
  match j:
    case None{}:
      IO.pure(Unit, Unit{})
    case Some{k}:
      do IO<Unit>:
        s2 : List<&2, O.oa.St> <- k(ss)
        more(s2)

def sv.own(fuel: Nat, +jobs: Chan(sv.Job()), ss: List<&2, O.oa.St>) -> IO(Unit):
  match fuel:
    case 0n:
      IO.pure(Unit, Unit{})
    case 1n+f:
      do IO<Unit>:
        j : Maybe<&1, sv.Job()> <- Chan.recv(sv.Job(), jobs)
        sv.own.got(j, ss, s => sv.own(f, jobs, s))

def sv.added(ss: List<&2, O.oa.St>) -> IO(List<&2, O.oa.St>):
  IO.pure(List<&2, O.oa.St>, ss)

# a new state kept, good for ten minutes (authorizeUrl's modifyMVar_; the
# keeper takes jobs in order, so a later use of it is run after this)
def sv.state.add(+env: sv.Env, +st: String, +now: Nat) -> IO(Unit):
  do IO<Unit>:
    s : Result<&1, &1, sv.Job(), Unit> <- Chan.send(sv.Job(), sv.jobs(env), ss => sv.added(O.oa.add(ss, st, now)))
    return Unit{}

def sv.took(+reply: Chan(Bool), t: O.oa.Took) -> IO(List<&2, O.oa.St>):
  match t:
    case O.oa.Took{left, ok}:
      do IO<List<&2, O.oa.St>>:
        x : Result<&1, &1, Bool, Unit> <- Chan.send(Bool, reply, ok)
        return left

def sv.bool(m: Maybe<&1, Bool>) -> Bool:
  match m:
    case Some{b}:
      b
    case None{}:
      False{}

def sv.state.use.with(+env: sv.Env, +st: String, +now: Nat, +reply: Chan(Bool)) -> IO(Bool):
  do IO<Bool>:
    s : Result<&1, &1, sv.Job(), Unit> <- Chan.send(sv.Job(), sv.jobs(env), ss => sv.took(reply, O.oa.consume(ss, st, now)))
    got : Maybe<&1, Bool> <- Chan.recv(Bool, reply)
    return sv.bool(got)

# a state used: whether it was live (consumeState)
def sv.state.use(+env: sv.Env, +st: String) -> IO(Bool):
  do IO<Bool>:
    now : Nat <- IO.now()
    reply : Chan(Bool) <- Chan.new(Bool, 1)
    sv.state.use.with(env, st, now, reply)

# Small things
# ------------

def sv.uuid.got(m: Maybe<&2, List<&2, U32>>) -> Result<&2, &2, String, String>:
  match m:
    case None{}:
      Fail{"no random bytes"}
    case Some{bs}:
      Done{Au.au.uuid(bs)}

# a version-4 UUID's text (nextRandom)
def sv.uuid() -> IO(Result<&2, &2, String, String>):
  IO.bind(Maybe<&2, List<&2, U32>>, Result<&2, &2, String, String>, E.en.bytes(16), m => IO.pure(Result<&2, &2, String, String>, sv.uuid.got(m)))

def sv.elem(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{y, rest}:
      String.eq(x, y) || sv.elem(rest, x)

def sv.one(b: Bool, +s: String) -> List<&2, String>:
  match b:
    case True{}:
      [s]
    case False{}:
      []

# the payment providers with credentials (enabledProviders)
def sv.enabled(+env: sv.Env) -> List<&2, String>:
  List.append(&2, String, sv.one(Py.mp.enabled(sv.mp(env)), "mercadopago"), sv.one(Py.sp.enabled(sv.sp(env)), "stripe"))

def sv.pick.at(hit: Bool, +p: String, en: List<&2, String>) -> Maybe<&2, String>:
  match hit:
    case True{}:
      Some{p}
    case False{}:
      List.head(&2, String, en)

# the requested provider if it is enabled, else the first one that is
def sv.pick(+en: List<&2, String>, m: Maybe<&2, String>) -> Maybe<&2, String>:
  match m:
    case None{}:
      List.head(&2, String, en)
    case Some{+p}:
      sv.pick.at(sv.elem(en, p), p, en)

def sv.int.got(-A: Data, r: Result<&2, &2, String, I.in.I>) -> sv.H(A, String):
  match r:
    case Done{i}:
      sv.H.pure(A, String, I.in.show(i))
    case Fail{m}:
      sv.stop(A, String, R.rt.Err{400, [], m})

# an Int64 capture's text in its one form ("+05" is "5"), or servant's 400
# (sv.app has answered one that does not read before routing)
def sv.int(-A: Data, +s: String) -> sv.H(A, String):
  sv.int.got(A, I.in.read(s))

# a request's body as servant reads it (aeson, Req.bend), or the 400 in
# aeson's words
def sv.body(-A: Data, -X: Data, r: Result<&2, &2, String, X>) -> sv.H(A, X):
  match r:
    case Done{x}:
      sv.H.pure(A, X, x)
    case Fail{m}:
      sv.stop(A, X, R.rt.Err{400, [], m})

def sv.products(ps: List<&2, T.ty.Product>) -> List<&2, C.js.Val(T.ty.Product.sh())>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      T.ty.Product.to(p) <> sv.products(rest)

def sv.summaries(ss: List<&2, T.ty.Summary>) -> List<&2, C.js.Val(T.ty.Summary.sh())>:
  match ss:
    case Nil{}:
      []
    case Con{s, rest}:
      T.ty.Summary.to(s) <> sv.summaries(rest)

def sv.messages(ms: List<&2, T.ty.Message>) -> List<&2, C.js.Val(T.ty.Message.sh())>:
  match ms:
    case Nil{}:
      []
    case Con{m, rest}:
      T.ty.Message.to(m) <> sv.messages(rest)

def sv.customers(cs: List<&2, T.ty.Customer>) -> List<&2, C.js.Val(T.ty.Customer.sh())>:
  match cs:
    case Nil{}:
      []
    case Con{c, rest}:
      T.ty.Customer.to(c) <> sv.customers(rest)

# The customer's session
# ----------------------

def sv.me.tok(-A: Data, +env: sv.Env, t: Maybe<&2, String>) -> sv.H(A, Maybe<&2, D.db.Me>):
  match t:
    case None{}:
      sv.H.pure(A, Maybe<&2, D.db.Me>, None{})
    case Some{+tok}:
      sv.q(A, Maybe<&2, D.db.Me>, D.db.user.session(sv.pg(env), tok))

# the customer a Cookie header names, if any (currentUser)
def sv.me(-A: Data, +env: sv.Env, c: Maybe<&2, String>) -> sv.H(A, Maybe<&2, D.db.Me>):
  sv.me.tok(A, env, Au.au.token.m(Au.au.user(), c))

def sv.me.or(-A: Data, m: Maybe<&2, D.db.Me>) -> sv.H(A, D.db.Me):
  sv.or(A, D.db.Me, m, sv.no(A, 401))

# Payments
# --------

# `if` in a handler, its branches run only when taken
def sv.ifs(-A: Data, -X: Data, b: Bool, t: Unit -> sv.H(A, X), e: Unit -> sv.H(A, X)) -> sv.H(A, X):
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def sv.applied(-A: Data, +env: sv.Env, +oid: Nat, +pid: String, +st: String) -> sv.H(A, Unit):
  do sv.H<A, Unit>:
    m : Bool <- sv.ifs(A, Bool, String.eq(st, "approved"),
      u => sv.q(A, Bool, D.db.transition(sv.pg(env), Nat.show(oid), T.ty.Paid{}, Some{"pago MP " ++ pid})),
      u => sv.ifs(A, Bool, sv.elem(["rejected", "cancelled", "refunded", "charged_back"], st),
        v => sv.q(A, Bool, D.db.transition(sv.pg(env), Nat.show(oid), T.ty.Cancelled{}, Some{"pago MP " ++ st})),
        v => sv.H.pure(A, Bool, False{})))
    return Unit{}

# A Mercado Pago payment's status onto the order (applyPaymentStatus)
def sv.apply(-A: Data, +env: sv.Env, +oid: Nat, +pid: String, +st: String) -> sv.H(A, Unit):
  do sv.H<A, Unit>:
    u : Unit <- sv.q(A, Unit, D.db.payment(sv.pg(env), oid, pid, st))
    sv.applied(A, env, oid, pid, st)

# The storefront's handlers (storeServer)
# ---------------------------------------

def sv.Prods() -> Data:
  List<&2, C.js.Val(T.ty.Product.sh())>

def sv.Sums() -> Data:
  List<&2, C.js.Val(T.ty.Summary.sh())>

# GET /api/products
def sv.h.products(+env: sv.Env) -> IO(R.rt.Reply<sv.Prods()>):
  sv.run(sv.Prods(), do sv.H<sv.Prods(), R.rt.Reply<sv.Prods()>>:
    ps : List<&2, T.ty.Product> <- sv.q(sv.Prods(), List<&2, T.ty.Product>, D.db.products(sv.pg(env)))
    return sv.ok(sv.Prods(), sv.products(ps)))

def sv.Placed() -> Data:
  C.js.Val(T.ty.Placed.sh())

# why a cart is refused (orderError)
def sv.why(w: D.db.Why) -> R.rt.Reply<sv.Placed()>:
  match w:
    case D.db.Empty{}:
      sv.say(sv.Placed(), 400, "carrito vacío")
    case D.db.Unknown{p}:
      sv.say(sv.Placed(), 400, "producto desconocido")
    case D.db.Short{n}:
      sv.say(sv.Placed(), 409, "sin existencias")

def sv.made(p: D.db.Placed) -> sv.H(sv.Placed(), D.db.Placed):
  match p:
    case D.db.Refused{w}:
      sv.stop(sv.Placed(), D.db.Placed, sv.why(w))
    case D.db.Broke{e}:
      sv.q(sv.Placed(), D.db.Placed, IO.pure(Result<&2, &2, String, D.db.Placed>, Fail{e}))
    case D.db.Placed{id, ref, ls}:
      sv.H.pure(sv.Placed(), D.db.Placed, D.db.Placed{id, ref, ls})

def sv.attach(+env: sv.Env, +oid: Nat, m: Maybe<&2, D.db.Me>) -> sv.H(sv.Placed(), Unit):
  match m:
    case None{}:
      sv.skip(sv.Placed())
    case Some{D.db.Me{+uid, u}}:
      sv.q(sv.Placed(), Unit, D.db.order.user(sv.pg(env), oid, uid))

# a provider's session for the order (its id and URL), asked of it
def sv.ask.session(+env: sv.Env, +stripe: Bool, +ref: String, +ls: List<&2, T.ty.Line>) -> sv.H(sv.Placed(), Maybe<&2, Py.mp.Two>):
  sv.ifs(sv.Placed(), Maybe<&2, Py.mp.Two>, stripe,
    u => sv.q(sv.Placed(), Maybe<&2, Py.mp.Two>, Py.sp.session(sv.curl(env), sv.sp(env), ref, ls)),
    u => sv.q(sv.Placed(), Maybe<&2, Py.mp.Two>, Py.mp.preference(sv.curl(env), sv.mp(env), ref, ls)))

def sv.record(+env: sv.Env, +stripe: Bool, +oid: Nat, +sid: String) -> sv.H(sv.Placed(), Unit):
  sv.ifs(sv.Placed(), Unit, stripe,
    u => sv.q(sv.Placed(), Unit, D.db.stripe.session(sv.pg(env), oid, sid)),
    u => sv.q(sv.Placed(), Unit, D.db.preference(sv.pg(env), oid, sid)))

# the session recorded, the order moved to PendingPayment: its URL
def sv.recorded(+env: sv.Env, +stripe: Bool, +oid: Nat, m: Maybe<&2, Py.mp.Two>) -> sv.H(sv.Placed(), Maybe<&2, String>):
  match m:
    case None{}:
      sv.H.pure(sv.Placed(), Maybe<&2, String>, None{})
    case Some{Py.mp.Two{+sid, url}}:
      do sv.H<sv.Placed(), Maybe<&2, String>>:
        u : Unit <- sv.record(env, stripe, oid, sid)
        moved : Bool <- sv.q(sv.Placed(), Bool, D.db.transition(sv.pg(env), Nat.show(oid), T.ty.PendingPayment{}, Some{"sesión de pago " ++ sid}))
        return Some{url}

def sv.pay.with(+env: sv.Env, +stripe: Bool, +oid: Nat, +ref: String, +ls: List<&2, T.ty.Line>) -> sv.H(sv.Placed(), Maybe<&2, String>):
  do sv.H<sv.Placed(), Maybe<&2, String>>:
    m : Maybe<&2, Py.mp.Two> <- sv.ask.session(env, stripe, ref, ls)
    sv.recorded(env, stripe, oid, m)

# the payment session's URL with the chosen provider, if any
def sv.pay(+env: sv.Env, p: Maybe<&2, String>, +oid: Nat, +ref: String, +ls: List<&2, T.ty.Line>) -> sv.H(sv.Placed(), Maybe<&2, String>):
  match p:
    case None{}:
      sv.H.pure(sv.Placed(), Maybe<&2, String>, None{})
    case Some{+name}:
      sv.ifs(sv.Placed(), Maybe<&2, String>, String.eq(name, "stripe"), u => sv.pay.with(env, True{}, oid, ref, ls),
        u => sv.ifs(sv.Placed(), Maybe<&2, String>, String.eq(name, "mercadopago"), v => sv.pay.with(env, False{}, oid, ref, ls),
          v => sv.H.pure(sv.Placed(), Maybe<&2, String>, None{})))

def sv.placed(+env: sv.Env, +c: Maybe<&2, String>, want: Maybe<&2, String>, p: D.db.Placed) -> sv.H(sv.Placed(), R.rt.Reply<sv.Placed()>):
  match p:
    case D.db.Placed{+oid, +ref, +ls}:
      do sv.H<sv.Placed(), R.rt.Reply<sv.Placed()>>:
        me : Maybe<&2, D.db.Me> <- sv.me(sv.Placed(), env, c)
        u : Unit <- sv.attach(env, oid, me)
        url : Maybe<&2, String> <- sv.pay(env, sv.pick(sv.enabled(env), want), oid, ref, ls)
        return sv.ok(sv.Placed(), T.ty.Placed.to(T.ty.Placed{ref, url}))
    case x:
      sv.H.pure(sv.Placed(), R.rt.Reply<sv.Placed()>, sv.no(sv.Placed(), 500))

def sv.want(c: T.ty.Checkout) -> Maybe<&2, String>:
  match c:
    case T.ty.Checkout{n, e, p, a, items, pr}:
      pr

def sv.checkout(+env: sv.Env, +c: Maybe<&2, String>, +co: T.ty.Checkout) -> sv.H(sv.Placed(), R.rt.Reply<sv.Placed()>):
  do sv.H<sv.Placed(), R.rt.Reply<sv.Placed()>>:
    got : D.db.Placed <- sv.io(sv.Placed(), D.db.Placed, D.db.order.create(sv.pg(env), co))
    p : D.db.Placed <- sv.made(got)
    sv.placed(env, c, sv.want(co), p)

# POST /api/orders (checkoutH)
def sv.h.checkout(+env: sv.Env, +c: Maybe<&2, String>, +body: List<&2, U32>) -> IO(R.rt.Reply<sv.Placed()>):
  sv.run(sv.Placed(), do sv.H<sv.Placed(), R.rt.Reply<sv.Placed()>>:
    +co : T.ty.Checkout <- sv.body(sv.Placed(), T.ty.Checkout, Q.rq.checkout(body))
    sv.checkout(env, c, co))


def sv.is(m: Maybe<&2, String>, +s: String) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{x}:
      String.eq(x, s)

# a transition, its outcome dropped (`void . withDb env $ \c -> transition ..`)
def sv.moved(-A: Data, +env: sv.Env, +oid: Nat, +to: T.ty.St, +note: Maybe<&2, String>) -> sv.H(A, Unit):
  do sv.H<A, Unit>:
    b : Bool <- sv.q(A, Bool, D.db.transition(sv.pg(env), Nat.show(oid), to, note))
    return Unit{}

def sv.apply.two(-A: Data, +env: sv.Env, +oid: Nat, t: Py.mp.Two) -> sv.H(A, Unit):
  match t:
    case Py.mp.Two{+pid, +st}:
      sv.apply(A, env, oid, pid, st)

def sv.poll.stripe(+env: sv.Env, +oid: Nat, +s: String) -> sv.H(String, Unit):
  do sv.H<String, Unit>:
    paid : Maybe<&2, String> <- sv.q(String, Maybe<&2, String>, Py.sp.status(sv.curl(env), sv.sp(env), s))
    sv.when(String, sv.is(paid, "paid"), u => sv.moved(String, env, oid, T.ty.Paid{}, Some{"pago Stripe " ++ s}))

def sv.poll.mp(+env: sv.Env, +oid: Nat, +ref: String) -> sv.H(String, Unit):
  do sv.H<String, Unit>:
    m : Maybe<&2, Py.mp.Two> <- sv.q(String, Maybe<&2, Py.mp.Two>, Py.mp.search(sv.curl(env), sv.mp(env), ref))
    sv.for(String, Py.mp.Two, m, t => sv.apply.two(String, env, oid, t))

# the provider asked how the order's payment goes
def sv.poll(+env: sv.Env, +oid: Nat, +ref: String, p: Maybe<&2, String>, sid: Maybe<&2, String>) -> sv.H(String, Unit):
  match p sid:
    case Some{+name} Some{+s}:
      sv.ifs(String, Unit, String.eq(name, "stripe"), u => sv.poll.stripe(env, oid, s), u => sv.poll.mp(env, oid, ref))
    case x y:
      sv.poll.mp(env, oid, ref)

def sv.byref.st(m: Maybe<&2, D.db.ByRef>, st: T.ty.St) -> T.ty.St:
  match m:
    case None{}:
      st
    case Some{D.db.ByRef{i, s, p, x}}:
      s

def sv.polled(+env: sv.Env, +oid: Nat, +ref: String, st: T.ty.St, p: Maybe<&2, String>, sid: Maybe<&2, String>) -> sv.H(String, R.rt.Reply<String>):
  do sv.H<String, R.rt.Reply<String>>:
    due : Bool <- sv.q(String, Bool, D.db.poll.due(sv.pg(env), oid, 30n))
    u : Unit <- sv.when(String, due, x => sv.poll(env, oid, ref, p, sid))
    again : Maybe<&2, D.db.ByRef> <- sv.q(String, Maybe<&2, D.db.ByRef>, D.db.order.ref(sv.pg(env), ref))
    return sv.ok(String, T.ty.st.name(sv.byref.st(again, st)))

def sv.status.at(pending: Bool, +env: sv.Env, +ref: String, +oid: Nat, +st: T.ty.St, p: Maybe<&2, String>, sid: Maybe<&2, String>) -> sv.H(String, R.rt.Reply<String>):
  match pending:
    case False{}:
      sv.H.pure(String, R.rt.Reply<String>, sv.ok(String, T.ty.st.name(st)))
    case True{}:
      sv.polled(env, oid, ref, st, p, sid)

def sv.status.of(+env: sv.Env, +ref: String, b: D.db.ByRef) -> sv.H(String, R.rt.Reply<String>):
  match b:
    case D.db.ByRef{+oid, +st, p, sid}:
      sv.status.at(T.ty.st.eq(st, T.ty.PendingPayment{}), env, ref, oid, st, p, sid)

# GET /api/orders/:ref/status (orderStatusH): the order's state; while it
# waits for its payment, the provider is asked first (at most every 30 s),
# so the flow works without a webhook
def sv.h.status(+env: sv.Env, +ref: String) -> IO(R.rt.Reply<String>):
  sv.run(String, do sv.H<String, R.rt.Reply<String>>:
    m : Maybe<&2, D.db.ByRef> <- sv.q(String, Maybe<&2, D.db.ByRef>, D.db.order.ref(sv.pg(env), ref))
    b : D.db.ByRef <- sv.or(String, D.db.ByRef, m, sv.no(String, 404))
    sv.status.of(env, ref, b))

# GET /api/payment-config
def sv.h.paycfg(+env: sv.Env) -> IO(R.rt.Reply<C.js.Val(T.ty.PayCfg.sh())>):
  IO.pure(R.rt.Reply<C.js.Val(T.ty.PayCfg.sh())>, sv.ok(C.js.Val(T.ty.PayCfg.sh()), C.js.P{sv.enabled(env), Unit{}}))

def sv.blank(s: String) -> Bool:
  Bool.not(Maybe.is_some(&2, String, T.ty.nonempty(s)))

def sv.contact(+env: sv.Env, c: T.ty.Contact) -> sv.H(J.js.Json, R.rt.Reply<J.js.Json>):
  match c:
    case T.ty.Contact{+n, +e, +p, +m}:
      do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
        u : Unit <- sv.when(J.js.Json, sv.blank(n) || sv.blank(e) || sv.blank(m),
          x => sv.stop(J.js.Json, Unit, sv.say(J.js.Json, 400, "nombre, email y mensaje son obligatorios")))
        w : Unit <- sv.q(J.js.Json, Unit, D.db.contact.add(sv.pg(env), T.ty.Contact{n, e, p, m}))
        return sv.nc(J.js.Json, [])

# POST /api/contact (contactH)
def sv.h.contact(+env: sv.Env, +body: List<&2, U32>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    c : T.ty.Contact <- sv.body(J.js.Json, T.ty.Contact, Q.rq.contact(body))
    sv.contact(env, c))

# GET /api/auth/config
def sv.h.authcfg(+env: sv.Env) -> IO(R.rt.Reply<C.js.Val(T.ty.AuthCfg.sh())>):
  IO.pure(R.rt.Reply<C.js.Val(T.ty.AuthCfg.sh())>, sv.ok(C.js.Val(T.ty.AuthCfg.sh()), C.js.P{O.oa.names(sv.provs(env)), Unit{}}))

def sv.login.with(+env: sv.Env, +p: O.oa.Prov) -> sv.H(J.js.Json, R.rt.Reply<J.js.Json>):
  do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +st : String <- sv.q(J.js.Json, String, sv.uuid())
    now : Nat <- sv.io(J.js.Json, Nat, IO.now())
    u : Unit <- sv.io(J.js.Json, Unit, sv.state.add(env, st, now))
    return sv.redirect(J.js.Json, O.oa.authorize(sv.base(env), p, st), [])

# GET /api/auth/:provider/login (authLoginH): a new state, and off to the
# provider
def sv.h.auth.login(+env: sv.Env, +name: String) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    p : O.oa.Prov <- sv.or(J.js.Json, O.oa.Prov, O.oa.find(sv.provs(env), name), sv.say(J.js.Json, 404, "proveedor no habilitado"))
    sv.login.with(env, p))

def sv.fail.redirect() -> R.rt.Reply<J.js.Json>:
  sv.redirect(J.js.Json, "/#/cuenta?login=error", [W.wr.H{"Set-Cookie", ""}])

def sv.signed(+env: sv.Env, +name: String, cl: Maybe<&2, O.oa.Claims>) -> sv.H(J.js.Json, R.rt.Reply<J.js.Json>):
  match cl:
    case None{}:
      sv.H.pure(J.js.Json, R.rt.Reply<J.js.Json>, sv.fail.redirect())
    case Some{O.oa.Claims{+sub, +email, +nm}}:
      do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
        +token : String <- sv.q(J.js.Json, String, sv.uuid())
        uid : Nat <- sv.q(J.js.Json, Nat, D.db.user.upsert(sv.pg(env), name, sub, email, nm))
        u : Unit <- sv.q(J.js.Json, Unit, D.db.user.session.add(sv.pg(env), token, uid))
        return sv.redirect(J.js.Json, "/#/cuenta?login=ok", [W.wr.H{"Set-Cookie", Au.au.set(Au.au.user(), sv.secure(env), token)}])

def sv.exchange(+env: sv.Env, ok: Bool, +p: O.oa.Prov, +code: String) -> sv.H(J.js.Json, Maybe<&2, O.oa.Claims>):
  sv.ifs(J.js.Json, Maybe<&2, O.oa.Claims>, ok,
    u => sv.q(J.js.Json, Maybe<&2, O.oa.Claims>, O.oa.exchange(sv.curl(env), sv.base(env), p, code)),
    u => sv.H.pure(J.js.Json, Maybe<&2, O.oa.Claims>, None{}))

def sv.callback(+env: sv.Env, +name: String, p: Maybe<&2, O.oa.Prov>, code: Maybe<&2, String>, st: Maybe<&2, String>) -> sv.H(J.js.Json, R.rt.Reply<J.js.Json>):
  match p code st:
    case Some{+pr} Some{+cd} Some{+s}:
      do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
        ok : Bool <- sv.io(J.js.Json, Bool, sv.state.use(env, s))
        cl : Maybe<&2, O.oa.Claims> <- sv.exchange(env, ok, pr, cd)
        sv.signed(env, name, cl)
    case x y z:
      sv.H.pure(J.js.Json, R.rt.Reply<J.js.Json>, sv.fail.redirect())

# GET /api/auth/:provider/callback?code&state (authCallbackH): the state
# used, the code exchanged, the customer made or refreshed and signed in
def sv.h.callback(+env: sv.Env, +name: String, code: Maybe<&2, String>, st: Maybe<&2, String>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, sv.callback(env, name, O.oa.find(sv.provs(env), name), code, st))

def sv.Usr() -> Data:
  C.js.Val(T.ty.User.sh())

def sv.user.of(m: D.db.Me) -> C.js.Val(T.ty.User.sh()):
  match m:
    case D.db.Me{i, u}:
      T.ty.User.to(u)

def sv.me.uid(m: D.db.Me) -> Nat:
  match m:
    case D.db.Me{i, u}:
      i

# GET /api/me
def sv.h.me(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Usr()>):
  sv.run(sv.Usr(), do sv.H<sv.Usr(), R.rt.Reply<sv.Usr()>>:
    m : Maybe<&2, D.db.Me> <- sv.me(sv.Usr(), env, c)
    me : D.db.Me <- sv.me.or(sv.Usr(), m)
    return sv.ok(sv.Usr(), sv.user.of(me)))

# POST /api/logout (userLogoutH)
def sv.h.logout(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    u : Unit <- sv.for(J.js.Json, String, Au.au.token.m(Au.au.user(), c), t => sv.q(J.js.Json, Unit, D.db.user.session.drop(sv.pg(env), t)))
    return sv.nc(J.js.Json, [W.wr.H{"Set-Cookie", Au.au.clear(Au.au.user(), sv.secure(env))}]))

# GET /api/my-orders
def sv.h.myorders(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Sums()>):
  sv.run(sv.Sums(), do sv.H<sv.Sums(), R.rt.Reply<sv.Sums()>>:
    m : Maybe<&2, D.db.Me> <- sv.me(sv.Sums(), env, c)
    me : D.db.Me <- sv.me.or(sv.Sums(), m)
    os : List<&2, T.ty.Summary> <- sv.q(sv.Sums(), List<&2, T.ty.Summary>, D.db.orders.user(sv.pg(env), sv.me.uid(me)))
    return sv.ok(sv.Sums(), sv.summaries(os)))

# Stripe's events: a session paid moves its order to Paid; one failed or
# expired, to Cancelled
def sv.stripe.move(+env: sv.Env, +ty: String, +obj: Maybe<&2, J.js.Json>, +sid: String, +oid: Nat) -> sv.H(J.js.Json, Unit):
  sv.ifs(J.js.Json, Unit, sv.elem(["checkout.session.completed", "checkout.session.async_payment_succeeded"], ty) && sv.is(U.ut.str("payment_status", obj), "paid"),
    u => sv.moved(J.js.Json, env, oid, T.ty.Paid{}, Some{"pago Stripe " ++ sid}),
    u => sv.when(J.js.Json, sv.elem(["checkout.session.async_payment_failed", "checkout.session.expired"], ty),
      v => sv.moved(J.js.Json, env, oid, T.ty.Cancelled{}, Some{"Stripe " ++ ty})))

def sv.stripe.sid(+env: sv.Env, +ty: String, +obj: Maybe<&2, J.js.Json>, +sid: String) -> sv.H(J.js.Json, Unit):
  do sv.H<J.js.Json, Unit>:
    m : Maybe<&2, Nat> <- sv.q(J.js.Json, Maybe<&2, Nat>, D.db.order.stripe(sv.pg(env), sid))
    sv.for(J.js.Json, Nat, m, oid => sv.stripe.move(env, ty, obj, sid, oid))

def sv.stripe.event(+env: sv.Env, +ev: J.js.Json) -> sv.H(J.js.Json, Unit):
  sv.for(J.js.Json, String, U.ut.str("id", U.ut.field("object", U.ut.field("data", Some{ev}))),
    sid => sv.stripe.sid(env, Maybe.default(&2, String, U.ut.str("type", Some{ev}), ""), U.ut.field("object", U.ut.field("data", Some{ev})), sid))

# POST /api/webhooks/stripe (stripeWebhookH): the raw body's signature
# checked, then its event read; always 200 (Stripe retries on anything else)
def sv.h.stripe(+env: sv.Env, sig: Maybe<&2, String>, +body: List<&2, U32>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    u : Unit <- sv.when(J.js.Json, Py.sp.verify(sv.sp(env), sig, body),
      x => sv.for(J.js.Json, J.js.Json, J.js.parse(W.wr.utf8(body)), ev => sv.stripe.event(env, ev)))
    return sv.nc(J.js.Json, []))

def sv.byref.id(b: D.db.ByRef) -> Nat:
  match b:
    case D.db.ByRef{i, s, p, x}:
      i

def sv.mp.order(+env: sv.Env, +d: String, t: Py.mp.Two) -> sv.H(J.js.Json, Unit):
  match t:
    case Py.mp.Two{+ext, +st}:
      do sv.H<J.js.Json, Unit>:
        m : Maybe<&2, D.db.ByRef> <- sv.q(J.js.Json, Maybe<&2, D.db.ByRef>, D.db.order.ref(sv.pg(env), ext))
        sv.for(J.js.Json, D.db.ByRef, m, b => sv.apply(J.js.Json, env, sv.byref.id(b), d, st))

def sv.mp.fetch(+env: sv.Env, +d: String) -> sv.H(J.js.Json, Unit):
  do sv.H<J.js.Json, Unit>:
    m : Maybe<&2, Py.mp.Two> <- sv.q(J.js.Json, Maybe<&2, Py.mp.Two>, Py.mp.payment(sv.curl(env), sv.mp(env), d))
    sv.for(J.js.Json, Py.mp.Two, m, t => sv.mp.order(env, d, t))

def sv.mp.data(+env: sv.Env, pay: Bool, sig: Maybe<&2, String>, rid: Maybe<&2, String>, +d: String) -> sv.H(J.js.Json, Unit):
  sv.when(J.js.Json, pay && Py.mp.verify(sv.mp(env), sig, rid, d), u => sv.mp.fetch(env, d))

def sv.is.payment(+j: J.js.Json) -> Bool:
  sv.is(U.ut.str("type", Some{j}), "payment") || sv.is(U.ut.str("topic", Some{j}), "payment")

# POST /api/webhooks/mercadopago (mpWebhookH): a payment notification,
# its signature checked, the payment looked up and applied to its order;
# always 200
def sv.h.mp(+env: sv.Env, sig: Maybe<&2, String>, rid: Maybe<&2, String>, +body: List<&2, U32>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +j : J.js.Json <- sv.body(J.js.Json, J.js.Json, Q.rq.value(body))
    u : Unit <- sv.for(J.js.Json, String, U.ut.id("id", U.ut.field("data", Some{j})), d => sv.mp.data(env, sv.is.payment(j), sig, rid, d))
    return sv.nc(J.js.Json, []))

# The admin's handlers (adminServer)
# ----------------------------------

def sv.status.ok(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Bool:
  match r:
    case Done{(+st, out)}:
      U32.is_eq(st, 0)
    case Fail{e}:
      False{}

# whether pw is the admin's password (verifyPassword): bcrypt, checked by
# this program run again (`directo-backend bcrypt-check`), so a check (a
# quarter of a second) leaves the event loop free
def sv.check(+hash: String, +pw: String) -> IO(Bool):
  IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, Bool,
    Process.run("/proc/self/exe", ["bcrypt-check"], Au.au.line1(hash) ++ "\n" ++ pw, 4096, 120000),
    r => IO.pure(Bool, sv.status.ok(r)))

def sv.admin.in(+env: sv.Env, ok: Bool) -> sv.H(J.js.Json, R.rt.Reply<J.js.Json>):
  match ok:
    case False{}:
      sv.H.pure(J.js.Json, R.rt.Reply<J.js.Json>, sv.say(J.js.Json, 401, "contraseña incorrecta"))
    case True{}:
      do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
        +token : String <- sv.q(J.js.Json, String, sv.uuid())
        u : Unit <- sv.q(J.js.Json, Unit, D.db.session.add(sv.pg(env), token))
        return sv.nc(J.js.Json, [W.wr.H{"Set-Cookie", Au.au.set(Au.au.admin(), sv.secure(env), token)}])

# POST /api/admin/login (loginH)
def sv.h.admin.login(+env: sv.Env, +body: List<&2, U32>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +pw : String <- sv.body(J.js.Json, String, Q.rq.login(body))
    ok : Bool <- sv.io(J.js.Json, Bool, sv.check(sv.hash(env), pw))
    sv.admin.in(env, ok))

# POST /api/admin/logout (logoutH)
def sv.h.admin.logout(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    u : Unit <- sv.for(J.js.Json, String, Au.au.token.m(Au.au.admin(), c), t => sv.q(J.js.Json, Unit, D.db.session.drop(sv.pg(env), t)))
    return sv.nc(J.js.Json, [W.wr.H{"Set-Cookie", Au.au.clear(Au.au.admin(), sv.secure(env))}]))

def sv.admin.tok(-A: Data, +env: sv.Env, t: Maybe<&2, String>) -> sv.H(A, Unit):
  match t:
    case None{}:
      sv.stop(A, Unit, sv.no(A, 401))
    case Some{+tok}:
      do sv.H<A, Unit>:
        ok : Bool <- sv.q(A, Bool, D.db.session.live(sv.pg(env), tok))
        sv.when(A, Bool.not(ok), u => sv.stop(A, Unit, sv.no(A, 401)))

# the admin's session checked (requireAdmin): 401 without one
def sv.admin(-A: Data, +env: sv.Env, c: Maybe<&2, String>) -> sv.H(A, Unit):
  sv.admin.tok(A, env, Au.au.token.m(Au.au.admin(), c))

def sv.Prod() -> Data:
  C.js.Val(T.ty.Product.sh())

# a product's input (its body read before the session is checked, as
# servant reads it)
def sv.pinput(-A: Data, +body: List<&2, U32>) -> sv.H(A, T.ty.PInput):
  sv.body(A, T.ty.PInput, Q.rq.pinput(body))

# the protected routes (ProtectedAPI), each after the session's check

def sv.h.a.me(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    u : Unit <- sv.admin(J.js.Json, env, c)
    return sv.nc(J.js.Json, []))

def sv.h.a.products(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Prods()>):
  sv.run(sv.Prods(), do sv.H<sv.Prods(), R.rt.Reply<sv.Prods()>>:
    u : Unit <- sv.admin(sv.Prods(), env, c)
    ps : List<&2, T.ty.Product> <- sv.q(sv.Prods(), List<&2, T.ty.Product>, D.db.products.all(sv.pg(env)))
    return sv.ok(sv.Prods(), sv.products(ps)))

def sv.h.a.add(+env: sv.Env, +c: Maybe<&2, String>, +body: List<&2, U32>) -> IO(R.rt.Reply<sv.Prod()>):
  sv.run(sv.Prod(), do sv.H<sv.Prod(), R.rt.Reply<sv.Prod()>>:
    p : T.ty.PInput <- sv.pinput(sv.Prod(), body)
    u : Unit <- sv.admin(sv.Prod(), env, c)
    x : T.ty.Product <- sv.q(sv.Prod(), T.ty.Product, D.db.product.insert(sv.pg(env), p))
    return sv.ok(sv.Prod(), T.ty.Product.to(x)))

def sv.h.a.put(+env: sv.Env, +c: Maybe<&2, String>, +i: String, +body: List<&2, U32>) -> IO(R.rt.Reply<sv.Prod()>):
  sv.run(sv.Prod(), do sv.H<sv.Prod(), R.rt.Reply<sv.Prod()>>:
    +id : String <- sv.int(sv.Prod(), i)
    p : T.ty.PInput <- sv.pinput(sv.Prod(), body)
    u : Unit <- sv.admin(sv.Prod(), env, c)
    m : Maybe<&2, T.ty.Product> <- sv.q(sv.Prod(), Maybe<&2, T.ty.Product>, D.db.product.update(sv.pg(env), id, p))
    x : T.ty.Product <- sv.or(sv.Prod(), T.ty.Product, m, sv.no(sv.Prod(), 404))
    return sv.ok(sv.Prod(), T.ty.Product.to(x)))

def sv.h.a.del(+env: sv.Env, +c: Maybe<&2, String>, +i: String) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +id : String <- sv.int(J.js.Json, i)
    u : Unit <- sv.admin(J.js.Json, env, c)
    w : Unit <- sv.q(J.js.Json, Unit, D.db.product.off(sv.pg(env), id))
    return sv.nc(J.js.Json, []))

def sv.st.q(m: Maybe<&2, String>) -> Maybe<&2, T.ty.St>:
  match m:
    case None{}:
      None{}
    case Some{+s}:
      T.ty.st.read(s)

def sv.h.a.orders(+env: sv.Env, +c: Maybe<&2, String>, s: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Sums()>):
  sv.run(sv.Sums(), do sv.H<sv.Sums(), R.rt.Reply<sv.Sums()>>:
    u : Unit <- sv.admin(sv.Sums(), env, c)
    os : List<&2, T.ty.Summary> <- sv.q(sv.Sums(), List<&2, T.ty.Summary>, D.db.orders(sv.pg(env), sv.st.q(s)))
    return sv.ok(sv.Sums(), sv.summaries(os)))

def sv.Det() -> Data:
  C.js.Val(T.ty.Detail.sh())

def sv.h.a.order(+env: sv.Env, +c: Maybe<&2, String>, +i: String) -> IO(R.rt.Reply<sv.Det()>):
  sv.run(sv.Det(), do sv.H<sv.Det(), R.rt.Reply<sv.Det()>>:
    +id : String <- sv.int(sv.Det(), i)
    u : Unit <- sv.admin(sv.Det(), env, c)
    m : Maybe<&2, T.ty.Detail> <- sv.q(sv.Det(), Maybe<&2, T.ty.Detail>, D.db.detail(sv.pg(env), id))
    d : T.ty.Detail <- sv.or(sv.Det(), T.ty.Detail, m, sv.no(sv.Det(), 404))
    return sv.ok(sv.Det(), T.ty.Detail.to(d)))

def sv.Gui() -> Data:
  C.js.Val(T.ty.Guia.sh())

def sv.h.a.guia(+env: sv.Env, +c: Maybe<&2, String>, +i: String) -> IO(R.rt.Reply<sv.Gui()>):
  sv.run(sv.Gui(), do sv.H<sv.Gui(), R.rt.Reply<sv.Gui()>>:
    +id : String <- sv.int(sv.Gui(), i)
    u : Unit <- sv.admin(sv.Gui(), env, c)
    m : Maybe<&2, T.ty.Guia> <- sv.q(sv.Gui(), Maybe<&2, T.ty.Guia>, D.db.guia(sv.pg(env), id))
    g : T.ty.Guia <- sv.or(sv.Gui(), T.ty.Guia, m, sv.no(sv.Gui(), 404))
    return sv.ok(sv.Gui(), T.ty.Guia.to(g)))

# a move made, or 409 (ensure)
def sv.ensure(ok: Bool) -> R.rt.Reply<J.js.Json>:
  match ok:
    case True{}:
      sv.nc(J.js.Json, [])
    case False{}:
      sv.say(J.js.Json, 409, "transición inválida")

# an order moved by the admin (transitionH)
def sv.h.a.move(+env: sv.Env, +c: Maybe<&2, String>, +i: String, +to: T.ty.St, +note: Maybe<&2, String>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +id : String <- sv.int(J.js.Json, i)
    u : Unit <- sv.admin(J.js.Json, env, c)
    ok : Bool <- sv.q(J.js.Json, Bool, D.db.transition(sv.pg(env), id, to, note))
    return sv.ensure(ok))

def sv.waybill(+env: sv.Env, +id: String, +w: String, moved: Bool) -> sv.H(J.js.Json, Bool):
  match moved:
    case True{}:
      do sv.H<J.js.Json, Bool>:
        u : Unit <- sv.q(J.js.Json, Unit, D.db.waybill.set(sv.pg(env), id, w))
        return True{}
    case False{}:
      sv.H.pure(J.js.Json, Bool, False{})

# shipped, with DHL's waybill (shipH)
def sv.h.a.ship(+env: sv.Env, +c: Maybe<&2, String>, +i: String, +body: List<&2, U32>) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +id : String <- sv.int(J.js.Json, i)
    +w : String <- sv.body(J.js.Json, String, Q.rq.ship(body))
    u : Unit <- sv.admin(J.js.Json, env, c)
    moved : Bool <- sv.q(J.js.Json, Bool, D.db.transition(sv.pg(env), id, T.ty.Shipped{}, Some{"guía DHL: " ++ w}))
    ok : Bool <- sv.waybill(env, id, w, moved)
    return sv.ensure(ok))

def sv.Custs() -> Data:
  List<&2, C.js.Val(T.ty.Customer.sh())>

def sv.h.a.customers(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Custs()>):
  sv.run(sv.Custs(), do sv.H<sv.Custs(), R.rt.Reply<sv.Custs()>>:
    u : Unit <- sv.admin(sv.Custs(), env, c)
    cs : List<&2, T.ty.Customer> <- sv.q(sv.Custs(), List<&2, T.ty.Customer>, D.db.customers(sv.pg(env)))
    return sv.ok(sv.Custs(), sv.customers(cs)))

def sv.h.a.cust.orders(+env: sv.Env, +c: Maybe<&2, String>, +e: String) -> IO(R.rt.Reply<sv.Sums()>):
  sv.run(sv.Sums(), do sv.H<sv.Sums(), R.rt.Reply<sv.Sums()>>:
    u : Unit <- sv.admin(sv.Sums(), env, c)
    os : List<&2, T.ty.Summary> <- sv.q(sv.Sums(), List<&2, T.ty.Summary>, D.db.orders.email(sv.pg(env), e))
    return sv.ok(sv.Sums(), sv.summaries(os)))

def sv.Msgs() -> Data:
  List<&2, C.js.Val(T.ty.Message.sh())>

def sv.h.a.messages(+env: sv.Env, +c: Maybe<&2, String>) -> IO(R.rt.Reply<sv.Msgs()>):
  sv.run(sv.Msgs(), do sv.H<sv.Msgs(), R.rt.Reply<sv.Msgs()>>:
    u : Unit <- sv.admin(sv.Msgs(), env, c)
    ms : List<&2, T.ty.Message> <- sv.q(sv.Msgs(), List<&2, T.ty.Message>, D.db.messages(sv.pg(env)))
    return sv.ok(sv.Msgs(), sv.messages(ms)))

def sv.h.a.read(+env: sv.Env, +c: Maybe<&2, String>, +i: String) -> IO(R.rt.Reply<J.js.Json>):
  sv.run(J.js.Json, do sv.H<J.js.Json, R.rt.Reply<J.js.Json>>:
    +id : String <- sv.int(J.js.Json, i)
    u : Unit <- sv.admin(J.js.Json, env, c)
    w : Unit <- sv.q(J.js.Json, Unit, D.db.message.read(sv.pg(env), id))
    return sv.nc(J.js.Json, []))

# The server
# ----------
#
# A handler for each route, in Api.bend's order (its type, rt.Server(api),
# is computed from the API).

def sv.protected(+env: sv.Env, +c: Maybe<&2, String>, +body: List<&2, U32>) -> R.rt.Server(A.ap.protected()):
  (sv.h.a.me(env, c),
  (sv.h.a.products(env, c),
  (v => sv.h.a.add(env, c, body),
  (i => v => sv.h.a.put(env, c, i, body),
  (i => sv.h.a.del(env, c, i),
  (s => sv.h.a.orders(env, c, s),
  (i => sv.h.a.order(env, c, i),
  (i => sv.h.a.guia(env, c, i),
  (i => sv.h.a.move(env, c, i, T.ty.Paid{}, Some{"pago confirmado manualmente"}),
  (i => v => sv.h.a.ship(env, c, i, body),
  (i => sv.h.a.move(env, c, i, T.ty.Completed{}, None{}),
  (i => sv.h.a.move(env, c, i, T.ty.Cancelled{}, Some{"cancelado por administrador"}),
  (sv.h.a.customers(env, c),
  (e => sv.h.a.cust.orders(env, c, e),
  (sv.h.a.messages(env, c),
   i => sv.h.a.read(env, c, i))))))))))))))))

def sv.admin.server(+env: sv.Env, +body: List<&2, U32>) -> R.rt.Server(A.ap.admin()):
  (v => sv.h.admin.login(env, body),
  (c => sv.h.admin.logout(env, c),
   +c => sv.protected(env, c, body)))

def sv.store.server(+env: sv.Env, +body: List<&2, U32>) -> R.rt.Server(A.ap.store()):
  (sv.h.products(env),
  (c => v => sv.h.checkout(env, c, body),
  (ref => sv.h.status(env, ref),
  (sv.h.paycfg(env),
  (v => sv.h.contact(env, body),
  (sv.h.authcfg(env),
  (p => sv.h.auth.login(env, p),
  (p => code => st => sv.h.callback(env, p, code, st),
  (c => sv.h.me(env, c),
  (c => sv.h.logout(env, c),
  (c => sv.h.myorders(env, c),
  (sig => bs => sv.h.stripe(env, sig, bs),
   sig => rid => v => sv.h.mp(env, sig, rid, body)))))))))))))

# the handlers, given the request's body (each JSON body is read by its
# handler, as aeson reads it)
def sv.server(+env: sv.Env, +body: List<&2, U32>) -> R.rt.Server(A.ap.api()):
  (sv.store.server(env, body), sv.admin.server(env, body))

def sv.bad.at(r: Result<&2, &2, String, I.in.I>, more: Unit -> Maybe<&2, String>) -> Maybe<&2, String>:
  match r:
    case Fail{m}:
      Some{m}
    case Done{i}:
      more(Unit{})

# the first id that does not read: why not
def sv.bad(ps: List<&2, String>) -> Maybe<&2, String>:
  match ps:
    case Nil{}:
      None{}
    case Con{+p, rest}:
      sv.bad.at(I.in.read(p), u => sv.bad(rest))

def sv.routed(+env: sv.Env, +req: W.wr.Req, bad: Maybe<&2, String>) -> IO(W.wr.Resp):
  match bad:
    case Some{m}:
      IO.pure(W.wr.Resp, W.wr.Resp{400, [], W.wr.Text{m}})
    case None{}:
      IO.bind(W.wr.Resp, W.wr.Resp, R.rt.serve(A.ap.api(), sv.server(env, W.wr.req.body(req)), req), r => IO.pure(W.wr.Resp, sv.out(r)))

# a request answered: an id that does not read first (Api.bend's ap.ids),
# else what the API's handler answers
def sv.app.go(+env: sv.Env, +req: W.wr.Req) -> IO(W.wr.Resp):
  sv.routed(env, req, sv.bad(A.ap.ids(W.wr.req.path(req))))

def sv.app(env: sv.Env, req: W.wr.Req) -> IO(W.wr.Resp):
  sv.app.go(env, req)

# nothing answered before a body is read
def sv.pre(env: sv.Env, r: W.wr.Req) -> Maybe<&2, W.wr.Resp>:
  None{}

# Starting
# --------

def sv.listening(+host: String, +port: U32, +env: sv.Env, r: Result<&1, &1, U32 & String, Listener>) -> IO(Unit):
  match r:
    case Fail{e}:
      IO.die(Unit, 1, "directo-backend: cannot listen on " ++ host ++ ":" ++ U32.show(port))
    case Done{l}:
      do IO<Unit>:
        l2 : Listener <- Sv.wr.serve(~sv.Env, ~sv.app, ~sv.pre, 4000000000n, l, env, 16777216)
        return Unit{}

def sv.start(+host: String, +port: U32, +cfg: sv.Cfg) -> IO(Unit):
  do IO<Unit>:
    +jobs : Chan(sv.Job()) <- Chan.new(sv.Job(), 4096)
    IO.spawn(Unit, sv.own(4000000000n, jobs, []))
    IO.print("directo-backend listening on port " ++ U32.show(port))
    l : Result<&1, &1, U32 & String, Listener> <- TCP.listen(host, port)
    sv.listening(host, port, sv.Env{cfg, jobs}, l)

def sv.env.got(+dflt: String, r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{s}:
      s
    case Fail{e}:
      dflt

# an environment variable, or dflt when unset
def sv.getenv(name: String, +dflt: String) -> IO(String):
  do IO<String>:
    r : Result<&1, &1, U32 & String, String> <- IO.get_env(name)
    return sv.env.got(dflt, r)

def sv.env.m(r: Result<&1, &1, U32 & String, String>) -> Maybe<&2, String>:
  match r:
    case Done{s}:
      Some{s}
    case Fail{e}:
      None{}

# an environment variable, if set (even to "")
def sv.getenv.m(name: String) -> IO(Maybe<&2, String>):
  IO.bind(Result<&1, &1, U32 & String, String>, Maybe<&2, String>, IO.get_env(name), r => IO.pure(Maybe<&2, String>, sv.env.m(r)))

def sv.read.got(r: File & Result<&1, &1, U32 & String, String>) -> IO(Result<&2, &2, String, String>):
  match r:
    case (f, Done{s}):
      do IO<Result<&2, &2, String, String>>:
        File.close(f)
        return Done{s}
    case (f, Fail{(c, e)}):
      do IO<Result<&2, &2, String, String>>:
        File.close(f)
        return Fail{e}

def sv.read.open(r: Result<&1, &1, U32 & String, File>) -> IO(Result<&2, &2, String, String>):
  match r:
    case Fail{(c, e)}:
      IO.pure(Result<&2, &2, String, String>, Fail{e})
    case Done{f}:
      do IO<Result<&2, &2, String, String>>:
        x : File & Result<&1, &1, U32 & String, String> <- File.read(f, 1048576)
        sv.read.got(x)

# a small file's text
def sv.read(path: String) -> IO(Result<&2, &2, String, String>):
  do IO<Result<&2, &2, String, String>>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "r")
    sv.read.open(r)

def sv.hash.file(+path: String, r: Result<&2, &2, String, String>) -> IO(String):
  match r:
    case Done{s}:
      IO.pure(String, s)
    case Fail{e}:
      IO.die(String, 1, path ++ ": " ++ e)

def sv.hash.env(m: Maybe<&2, String>) -> IO(String):
  match m:
    case Some{SCon{c, t}}:
      IO.pure(String, SCon{c, t})
    case x:
      do IO<String>:
        IO.print_err("DIRECTO_ADMIN_PASSWORD_HASH is not set; using development admin password \"directo\".")
        return Au.au.dev.hash()

# the admin's bcrypt hash (getPasswordHash): the file named, else the
# variable if not empty, else the development hash
def sv.hash.load(file: Maybe<&2, String>) -> IO(String):
  match file:
    case Some{+path}:
      IO.bind(Result<&2, &2, String, String>, String, sv.read(path), r => sv.hash.file(path, r))
    case None{}:
      IO.bind(Maybe<&2, String>, String, sv.getenv.m("DIRECTO_ADMIN_PASSWORD_HASH"), m => sv.hash.env(m))

def sv.wrote(r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Bool):
  match r:
    case (f, Done{u}):
      do IO<Bool>:
        File.close(f)
        return True{}
    case (f, Fail{e}):
      do IO<Bool>:
        File.close(f)
        return False{}

def sv.write.open(+text: String, r: Result<&1, &1, U32 & String, File>) -> IO(Bool):
  match r:
    case Fail{e}:
      IO.pure(Bool, False{})
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, Unit>, Bool, File.write(f, text), x => sv.wrote(x))

# a file written whole; its mode then 0600 (chmod run as a program: Base
# has no call for it)
def sv.write.private(+path: String, +text: String) -> IO(Bool):
  do IO<Bool>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "w")
    ok : Bool <- sv.write.open(text, r)
    c : Result<&1, &1, U32 & String, U32 & (String & String)> <- Process.run("chmod", ["600", path], "", 4096, 10000)
    return ok && sv.status.ok(c)

def sv.pass.at(ok: Bool, +url: String, +bare: String) -> IO(String):
  match ok:
    case True{}:
      IO.pure(String, bare)
    case False{}:
      do IO<String>:
        IO.print_err("directo-backend: could not write PGPASSFILE; psql gets DATABASE_URL with its password")
        return url

def sv.pass.file(+url: String, +line: String, file: Maybe<&2, String>) -> IO(String):
  match file:
    case None{}:
      do IO<String>:
        IO.print_err("directo-backend: DATABASE_URL has a password and PGPASSFILE is not set; psql gets it on its command line")
        return url
    case Some{+path}:
      IO.bind(Bool, String, sv.write.private(path, line), ok => sv.pass.at(ok, url, Cn.cn.bare(url)))

# the URL psql is given: without its password, which goes to PGPASSFILE
def sv.pass(+url: String, m: Maybe<&2, String>) -> IO(String):
  match m:
    case None{}:
      IO.pure(String, url)
    case Some{+line}:
      IO.bind(Maybe<&2, String>, String, sv.getenv.m("PGPASSFILE"), f => sv.pass.file(url, line, f))

def sv.connected(r: Result<&2, &2, String, J.js.Json>) -> IO(Unit):
  match r:
    case Done{j}:
      IO.pure(Unit, Unit{})
    case Fail{e}:
      IO.die(Unit, 1, "directo-backend: cannot reach the database: " ++ e)

def sv.url(m: Maybe<&2, String>) -> IO(String):
  match m:
    case None{}:
      IO.die(String, 1, "DATABASE_URL is not set")
    case Some{u}:
      IO.pure(String, u)

def sv.some(m: Maybe<&2, String>) -> Maybe<&2, String>:
  m

# Serving (main's default)
def sv.serve() -> IO(Unit):
  do IO<Unit>:
    mu : Maybe<&2, String> <- sv.getenv.m("DATABASE_URL")
    +url : String <- sv.url(mu)
    +psql : String <- sv.getenv("DIRECTO_PSQL", "psql")
    +bare : String <- sv.pass(url, Cn.cn.line(url))
    c : Result<&2, &2, String, J.js.Json> <- P.pg.one(P.pg.Cfg{psql, bare}, P.pg.Q{"SELECT 1", []})
    sv.connected(c)
    +host : String <- sv.getenv("DIRECTO_HOST", "127.0.0.1")
    port : String <- sv.getenv("DIRECTO_PORT", "3002")
    +base : String <- sv.getenv("DIRECTO_PUBLIC_BASE_URL", "http://localhost")
    sec : String <- sv.getenv("DIRECTO_COOKIE_SECURE", "")
    curl : String <- sv.getenv("DIRECTO_CURL", "curl")
    hf : Maybe<&2, String> <- sv.getenv.m("DIRECTO_ADMIN_PASSWORD_HASH_FILE")
    hash : String <- sv.hash.load(hf)
    mt : Maybe<&2, String> <- sv.getenv.m("MERCADOPAGO_ACCESS_TOKEN")
    ms : Maybe<&2, String> <- sv.getenv.m("MERCADOPAGO_WEBHOOK_SECRET")
    ma : String <- sv.getenv("DIRECTO_MP_API", "https://api.mercadopago.com")
    sk : Maybe<&2, String> <- sv.getenv.m("STRIPE_SECRET_KEY")
    ss : Maybe<&2, String> <- sv.getenv.m("STRIPE_WEBHOOK_SECRET")
    sa : String <- sv.getenv("DIRECTO_STRIPE_API", "https://api.stripe.com")
    gi : String <- sv.getenv("DIRECTO_GOOGLE_CLIENT_ID", "")
    gs : String <- sv.getenv("DIRECTO_GOOGLE_CLIENT_SECRET", "")
    sv.start(host, Maybe.default(&2, U32, U32.read(port), 3002),
      sv.Cfg{P.pg.Cfg{psql, bare}, curl, base, String.eq(sec, "1"), hash, Py.mp.Cfg{mt, ms, base, ma}, Py.sp.Cfg{sk, ss, base, sa}, O.oa.google(gi, gs)})

# `directo-backend bcrypt-check`
# -------------------------------
#
# stdin is a bcrypt hash, a newline, then the password's UTF-8; exits 0
# when it is the password (its characters' low 8 bits, as Auth.hs's
# Char8.pack gives them to bcrypt), else 1.

def sv.in.end(done: Bool, f: File, +acc: List<&2, U32>, more: File -> List<&2, U32> -> IO(List<&2, U32>)) -> IO(List<&2, U32>):
  match done:
    case True{}:
      do IO<List<&2, U32>>:
        File.close(f)
        return acc
    case False{}:
      more(f, acc)

def sv.in.got(r: File & Result<&1, &1, U32 & String, List<&2, U32>>, +acc: List<&2, U32>, more: File -> List<&2, U32> -> IO(List<&2, U32>)) -> IO(List<&2, U32>):
  match r:
    case (f, Fail{e}):
      sv.in.end(True{}, f, acc, more)
    case (f, Done{+bs}):
      sv.in.end(List.is_empty(&2, U32, bs), f, List.append(&2, U32, acc, bs), more)

def sv.in.go(fuel: Nat, f: File, +acc: List<&2, U32>) -> IO(List<&2, U32>):
  match fuel:
    case 0n:
      sv.in.end(True{}, f, acc, g => a => IO.pure(List<&2, U32>, a))
    case 1n+p:
      do IO<List<&2, U32>>:
        r : File & Result<&1, &1, U32 & String, List<&2, U32>> <- File.read_bytes(f, 65536)
        sv.in.got(r, acc, g => a => sv.in.go(p, g, a))

def sv.in.opened(r: Result<&1, &1, U32 & String, File>) -> IO(List<&2, U32>):
  match r:
    case Fail{e}:
      IO.pure(List<&2, U32>, [])
    case Done{f}:
      sv.in.go(64n, f, [])

# stdin's bytes (up to 4 MB)
def sv.in.all() -> IO(List<&2, U32>):
  do IO<List<&2, U32>>:
    r : Result<&1, &1, U32 & String, File> <- File.open("/dev/stdin", "r")
    sv.in.opened(r)

def sv.nl.at(here: Bool, +b: U32, t: List<&2, U32>, r: List<&2, U32> & List<&2, U32>) -> List<&2, U32> & List<&2, U32>:
  match here r:
    case True{} x:
      ([], t)
    case False{} Tuple{l, rest}:
      (b <> l, rest)

# bytes cut at their first newline: before it, after it
def sv.nl(bs: List<&2, U32>) -> List<&2, U32> & List<&2, U32>:
  match bs:
    case Nil{}:
      ([], [])
    case Con{+b, +t}:
      sv.nl.at(U32.is_eq(b, 10), b, t, sv.nl(t))

def sv.bcrypt.check(r: List<&2, U32> & List<&2, U32>) -> IO(Unit):
  match r:
    case (+h, +pw):
      IO.exit(Bool.pick(U32, Bc.bc.check(Au.au.pw.bytes(W.wr.utf8(pw)), W.wr.utf8(h)), 0, 1))

def sv.bcrypt() -> IO(Unit):
  do IO<Unit>:
    bs : List<&2, U32> <- sv.in.all()
    sv.bcrypt.check(sv.nl(bs))

def sv.main(args: List<String>) -> IO(Unit):
  match args:
    case Nil{}:
      sv.serve()
    case Con{+a, Nil{}}:
      Bool.pick(IO(Unit), String.eq(a, "bcrypt-check"), sv.bcrypt(), IO.die(Unit, 2, "usage: directo-backend"))
    case x:
      IO.die(Unit, 2, "usage: directo-backend")

#   directo-backend                 serve the API (DIRECTO_PORT)
#   directo-backend bcrypt-check    (the sign-in's check, run by the backend itself)
def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    sv.main(List.drop(&1, String, args, 1n))
