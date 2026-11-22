import Base
import ../shared/Types.bend as T
import ./Common.bend as M
import ./ClientTypes.bend as K
import ./ClientState.bend as S
import ./ClientNav.bend as N
import ./ClientView.bend as V
import ../../bend-text/Text.bend as X
import ../../bend-frp/Web.bend as W

# directo's storefront (frontend/client) as a bend-frp app: its state is a
# fold of the page's inputs (`cl.update`), its view a function of the state
# (ClientView.bend). What it means is client/Main.hs's Dynamics, each the
# fold of its events: the view shown (the location's hash read once at the
# start, then each navigation, written back to the hash), the products, the
# signed-in customer, the providers, the cart (kept in localStorage: read at
# the start, written on every change; emptied when the hash says a payment
# went through), the forms' inputs and their requests.
#
# Every def is prefixed `cl.` (a program's defs share one namespace).

def cl.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

# the same, for a result that is a Type (a pair)
def cl.when(-A: Type, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def init() -> S.cs.S:
  S.cs.init()

# Inputs
# ------

type cl.G is Data:
  cl.GStart{}
  cl.GHash{+v: String}
  cl.GProducts{+v: String}
  cl.GMe{+v: String}
  cl.GMeFail{}
  cl.GAuths{+v: String}
  cl.GPays{+v: String}
  cl.GCart{+v: String}
  cl.GNav{+h: String}
  cl.GAdd{+a: String}
  cl.GAddQ{+a: String}
  cl.GSet{+a: String}
  cl.GRm{+a: String}
  cl.GSearch{+v: String}
  cl.GPill{+a: String}
  cl.GQtyDown{}
  cl.GQtyUp{}
  cl.GField{+a: String, +v: String}
  cl.GContact{}
  cl.GContacted{+ok: Bool}
  cl.GToCheckout{}
  cl.GPick{+a: String}
  cl.GPay{}
  cl.GPlaced{+v: String}
  cl.GPlacedFail{}
  cl.GLogin{+a: String}
  cl.GLogout{}
  cl.GLoggedOut{}
  cl.GMine{+v: String}
  cl.GTick{}
  cl.GStatus{+v: String}
  cl.GStatusFail{}
  cl.GOther{}

type cl.R is Type:
  cl.R{p: String, mk: String -> String -> cl.G}

# A longer name goes before a shorter one it begins with.
def cl.routes() -> List<&1, cl.R>:
  [cl.R{"start", a => v => cl.GStart{}}, cl.R{"hash", a => v => cl.GHash{v}},
   cl.R{"products:failed", a => v => cl.GOther{}}, cl.R{"products", a => v => cl.GProducts{v}},
   cl.R{"me:failed", a => v => cl.GMeFail{}}, cl.R{"me", a => v => cl.GMe{v}},
   cl.R{"auths:failed", a => v => cl.GOther{}}, cl.R{"auths", a => v => cl.GAuths{v}},
   cl.R{"pays:failed", a => v => cl.GOther{}}, cl.R{"pays", a => v => cl.GPays{v}},
   cl.R{"cart", a => v => cl.GCart{v}}, cl.R{"nav:", a => v => cl.GNav{a}},
   cl.R{"addq:", a => v => cl.GAddQ{a}}, cl.R{"add:", a => v => cl.GAdd{a}},
   cl.R{"set:", a => v => cl.GSet{a}}, cl.R{"rm:", a => v => cl.GRm{a}},
   cl.R{"search", a => v => cl.GSearch{v}}, cl.R{"pill:", a => v => cl.GPill{a}},
   cl.R{"qty-", a => v => cl.GQtyDown{}}, cl.R{"qty+", a => v => cl.GQtyUp{}},
   cl.R{"f:", a => v => cl.GField{a, v}},
   cl.R{"contacted:failed", a => v => cl.GContacted{False{}}}, cl.R{"contacted", a => v => cl.GContacted{True{}}},
   cl.R{"contact", a => v => cl.GContact{}}, cl.R{"tocheckout", a => v => cl.GToCheckout{}},
   cl.R{"pick:", a => v => cl.GPick{a}}, cl.R{"pay", a => v => cl.GPay{}},
   cl.R{"placed:failed", a => v => cl.GPlacedFail{}}, cl.R{"placed", a => v => cl.GPlaced{v}},
   cl.R{"login:", a => v => cl.GLogin{a}}, cl.R{"logout", a => v => cl.GLogout{}},
   cl.R{"loggedout", a => v => cl.GLoggedOut{}},
   cl.R{"mine:failed", a => v => cl.GMine{""}}, cl.R{"mine", a => v => cl.GMine{v}},
   cl.R{"tick", a => v => cl.GTick{}},
   cl.R{"status:failed", a => v => cl.GStatusFail{}}, cl.R{"status", a => v => cl.GStatus{v}}]

def cl.route.if(hit: Bool, +tag: String, +p: String, +v: String, mk: String -> String -> cl.G, more: Unit -> cl.G) -> cl.G:
  match hit:
    case True{}:
      mk(String.drop(tag, String.length(p)), v)
    case False{}:
      more(Unit{})

def cl.route.at(+p: String, mk: String -> String -> cl.G, +tag: String, +v: String, more: Unit -> cl.G) -> cl.G:
  cl.route.if(String.starts_with(tag, p), tag, p, v, mk, more)

def cl.route(rs: List<&1, cl.R>, +tag: String, +v: String) -> cl.G:
  match rs:
    case Nil{}:
      cl.GOther{}
    case Con{cl.R{p, mk}, t}:
      cl.route.at(p, mk, tag, v, u => cl.route(t, tag, v))

# Small things
# ------------

def cl.nat(+s: String) -> Nat:
  Maybe.default(&2, Nat, N.cn.cart.key(s), 0n)

def cl.none(+s: S.cs.S) -> S.cs.S & List<&2, W.Effect>:
  (s, [])

# the cart changed: kept in localStorage (every change of cartDyn)
def cl.cart.to(+s: S.cs.S, +c: List<&2, K.ck.Ln>) -> S.cs.S & List<&2, W.Effect>:
  (S.cs.cart.to(s, c), [W.StoreSet{"directo-cart", N.cn.cart.json(c)}])

def cl.is.pago(v: K.ck.V) -> Bool:
  match v:
    case K.ck.VPago{k, r}:
      True{}
    case x:
      False{}

def cl.is.exito(v: K.ck.V) -> Bool:
  match v:
    case K.ck.VPago{+k, r}:
      String.eq(k, "exito")
    case x:
      False{}

def cl.pago.ref(v: K.ck.V) -> String:
  match v:
    case K.ck.VPago{k, r}:
      r
    case x:
      ""

def cl.tick() -> List<&2, W.Effect>:
  [W.After{"tick", 3000}]

# The start: the hash read; what the page asks the backend for at once
def cl.started(+s: S.cs.S, +v: K.ck.V) -> S.cs.S & List<&2, W.Effect>:
  (S.cs.view.to(S.cs.start.to(s, v), v),
   List.append(&2, W.Effect,
     [M.cm.get("products", "/api/products"), M.cm.get("me", "/api/me"), M.cm.get("auths", "/api/auth/config"),
      M.cm.get("pays", "/api/payment-config"), W.StoreGet{"cart", "directo-cart"}],
     cl.if(List<&2, W.Effect>, cl.is.pago(v), u => cl.tick(), u => [])))

# the cart kept, unless the hash says it was paid for
def cl.cart.kept(+s: S.cs.S, +v: String) -> S.cs.S & List<&2, W.Effect>:
  cl.when(S.cs.S & List<&2, W.Effect>, cl.is.exito(S.cs.start(s)), u => (s, []), u => (S.cs.cart.to(s, N.cn.cart.read(v)), []))

# the signed-in customer (or none): its name and email fill the checkout's
# (prefillE), and its orders are asked for
def cl.me(+s: S.cs.S, m: Maybe<&2, T.ty.User>) -> S.cs.S & List<&2, W.Effect>:
  match m:
    case None{}:
      (S.cs.user.to(s, None{}), [])
    case Some{T.ty.User{+n, +e}}:
      (S.cs.oEmail.to(S.cs.oName.to(S.cs.user.to(s, Some{T.ty.User{n, e}}), n), e), [M.cm.get("mine", "/api/my-orders")])

def cl.auths(+s: S.cs.S, +ps: List<&2, String>) -> S.cs.S & List<&2, W.Effect>:
  cl.when(S.cs.S & List<&2, W.Effect>, Maybe.is_some(&2, T.ty.User, S.cs.user(s)),
    u => (S.cs.auths.to(s, ps), [M.cm.get("mine", "/api/my-orders")]), u => (S.cs.auths.to(s, ps), []))

def cl.cat.of(v: K.ck.V, +old: Maybe<&2, T.ty.Cat>) -> Maybe<&2, T.ty.Cat>:
  match v:
    case K.ck.VTienda{m}:
      m
    case x:
      old

# a navigation (navE): the view shown, the hash written, the store's
# category when it goes to the store (navCatE), a product's quantity back
# to one (its widget built again)
def cl.go(+s: S.cs.S, +v: K.ck.V) -> S.cs.S & List<&2, W.Effect>:
  (S.cs.qty.to(S.cs.cat.to(S.cs.view.to(s, v), cl.cat.of(v, S.cs.cat(s))), 1n), [M.cm.host("", "setHash", N.cn.hash(v))])

# a product's stock (none when it is not there)
def cl.stock.of(m: Maybe<&2, T.ty.Product>) -> Nat:
  match m:
    case None{}:
      0n
    case Some{T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}}:
      stock

def cl.shown.stock(+s: S.cs.S, v: K.ck.V) -> Nat:
  match v:
    case K.ck.VProducto{+slug}:
      cl.stock.of(V.cv.find(S.cs.products(s), slug))
    case x:
      0n

# SetQty from "pid:q"
def cl.set.two(+s: S.cs.S, t: X.tx.Two) -> S.cs.S & List<&2, W.Effect>:
  match t:
    case X.tx.Two{+a, +b}:
      cl.cart.to(s, N.cn.set(S.cs.cart(s), cl.nat(a), cl.nat(String.drop(b, 1n))))

# a form's input
def cl.field(+s: S.cs.S, +k: String, +v: String) -> S.cs.S:
  cl.if(S.cs.S, String.eq(k, "cName"), u => S.cs.cName.to(s, v),
  u => cl.if(S.cs.S, String.eq(k, "cEmail"), a => S.cs.cEmail.to(s, v),
  a => cl.if(S.cs.S, String.eq(k, "cPhone"), b => S.cs.cPhone.to(s, v),
  b => cl.if(S.cs.S, String.eq(k, "cMsg"), c => S.cs.cMsg.to(s, v),
  c => cl.if(S.cs.S, String.eq(k, "oName"), d => S.cs.oName.to(s, v),
  d => cl.if(S.cs.S, String.eq(k, "oEmail"), e => S.cs.oEmail.to(s, v),
  e => cl.if(S.cs.S, String.eq(k, "oPhone"), f => S.cs.oPhone.to(s, v),
  f => cl.if(S.cs.S, String.eq(k, "oCalle"), g => S.cs.oCalle.to(s, v),
  g => cl.if(S.cs.S, String.eq(k, "oNum"), h => S.cs.oNum.to(s, v),
  h => cl.if(S.cs.S, String.eq(k, "oCol"), i => S.cs.oCol.to(s, v),
  i => cl.if(S.cs.S, String.eq(k, "oCp"), j => S.cs.oCp.to(s, v),
  j => cl.if(S.cs.S, String.eq(k, "oCiu"), l => S.cs.oCiu.to(s, v),
  l => cl.if(S.cs.S, String.eq(k, "oEst"), m => S.cs.oEst.to(s, v),
  m => cl.if(S.cs.S, String.eq(k, "oRef"), n => S.cs.oRef.to(s, v), n => s))))))))))))))

# The contact form: sent when valid; its answer, a note
def cl.contact(+s: S.cs.S) -> S.cs.S & List<&2, W.Effect>:
  cl.when(S.cs.S & List<&2, W.Effect>, V.cv.contact.ok(s),
    u => (S.cs.cNote.to(S.cs.cNoteCls.to(S.cs.cBusy.to(s, True{}), ""), ""),
          [M.cm.post("contacted", "/api/contact", M.cm.contact.json(T.ty.Contact{S.cs.cName(s), S.cs.cEmail(s), S.cs.cPhone(s), S.cs.cMsg(s)}))]),
    u => (s, []))

def cl.contacted(+s: S.cs.S, ok: Bool) -> S.cs.S & List<&2, W.Effect>:
  match ok:
    case True{}:
      (S.cs.cNote.to(S.cs.cNoteCls.to(S.cs.cBusy.to(s, False{}), "ok"),
        "Gracias por contactarnos. Nos pondremos en contacto contigo tan pronto como sea posible."), [])
    case False{}:
      (S.cs.cNote.to(S.cs.cNoteCls.to(S.cs.cBusy.to(s, False{}), "error"),
        "Ups, hubo un error al enviar tu mensaje. Por favor inténtalo de nuevo más tarde."), [])

# The checkout: the order sent when valid
def cl.items(xs: List<&2, K.ck.Ln>) -> List<&2, M.cm.Item>:
  match xs:
    case Nil{}:
      []
    case Con{K.ck.Ln{p, q}, rest}:
      M.cm.Item{p, q} <> cl.items(rest)

def cl.order.json(+s: S.cs.S) -> String:
  M.cm.checkout.json(S.cs.oName(s), S.cs.oEmail(s), S.cs.oPhone(s),
    T.ty.Addr{S.cs.oCalle(s), S.cs.oNum(s), S.cs.oCol(s), S.cs.oCp(s), S.cs.oCiu(s), S.cs.oEst(s), T.ty.nonempty(S.cs.oRef(s))},
    cl.items(S.cs.cart(s)), V.cv.chosen(s))

def cl.pay(+s: S.cs.S) -> S.cs.S & List<&2, W.Effect>:
  cl.when(S.cs.S & List<&2, W.Effect>, V.cv.co.ok(s),
    u => (S.cs.oErr.to(S.cs.oBusy.to(s, True{}), ""), [M.cm.post("placed", "/api/orders", cl.order.json(s))]),
    u => (s, []))

def cl.offline(r: S.cs.S & List<&2, W.Effect>) -> S.cs.S & List<&2, W.Effect>:
  match r:
    case (+s, fx):
      (S.cs.cart.to(s, []), List.append(&2, W.Effect, fx, [W.StoreSet{"directo-cart", "{}"}]))

# placed: off to the provider's checkout, or (none) the order registered
# offline: the confirmation, the cart emptied
def cl.placed.at(+s: S.cs.S, m: Maybe<&2, T.ty.Placed>) -> S.cs.S & List<&2, W.Effect>:
  match m:
    case None{}:
      (s, [])
    case Some{T.ty.Placed{ref, Some{url}}}:
      (s, [M.cm.host("", "go", url)])
    case Some{T.ty.Placed{+ref, None{}}}:
      cl.offline(cl.go(S.cs.conf.to(s, ref), K.ck.VConfirmacion{}))

def cl.placed(+s: S.cs.S, +v: String) -> S.cs.S & List<&2, W.Effect>:
  cl.placed.at(S.cs.oBusy.to(s, False{}), M.cm.placed(v))

# Folding an input
# ----------------

def cl.apply(+s: S.cs.S, g: cl.G) -> S.cs.S & List<&2, W.Effect>:
  match g:
    case cl.GStart{}:
      (s, [M.cm.host("hash", "hash", "")])
    case cl.GHash{+v}:
      cl.started(s, N.cn.view(v))
    case cl.GProducts{+v}:
      (S.cs.products.to(s, M.cm.products(v)), [])
    case cl.GMe{+v}:
      cl.me(s, M.cm.user(v))
    case cl.GMeFail{}:
      (s, [])
    case cl.GAuths{+v}:
      cl.auths(s, M.cm.auths(v))
    case cl.GPays{+v}:
      (S.cs.pays.to(s, M.cm.pays(v)), [])
    case cl.GCart{+v}:
      cl.cart.kept(s, v)
    case cl.GNav{+h}:
      cl.go(s, N.cn.nav(h))
    case cl.GAdd{+a}:
      cl.cart.to(s, N.cn.add(S.cs.cart(s), cl.nat(a), 1n))
    case cl.GAddQ{+a}:
      cl.cart.to(s, N.cn.add(S.cs.cart(s), cl.nat(a), S.cs.qty(s)))
    case cl.GSet{+a}:
      cl.set.two(s, X.tx.break.on(":", a))
    case cl.GRm{+a}:
      cl.cart.to(s, N.cn.rm(S.cs.cart(s), cl.nat(a)))
    case cl.GSearch{+v}:
      (S.cs.search.to(s, v), [])
    case cl.GPill{+a}:
      (S.cs.cat.to(s, T.ty.cat.of.json(a)), [])
    case cl.GQtyDown{}:
      (S.cs.qty.to(s, Nat.max(1n, Nat.sub(S.cs.qty(s), 1n))), [])
    case cl.GQtyUp{}:
      (S.cs.qty.to(s, Nat.min(Nat.max(1n, cl.shown.stock(s, S.cs.view(s))), Nat.add(S.cs.qty(s), 1n))), [])
    case cl.GField{+a, +v}:
      (cl.field(s, a, v), [])
    case cl.GContact{}:
      cl.contact(s)
    case cl.GContacted{ok}:
      cl.contacted(s, ok)
    case cl.GToCheckout{}:
      cl.when(S.cs.S & List<&2, W.Effect>, List.is_empty(&2, K.ck.Ln, S.cs.cart(s)), u => (s, []), u => cl.go(s, K.ck.VCheckout{}))
    case cl.GPick{+a}:
      (S.cs.pick.to(s, Some{a}), [])
    case cl.GPay{}:
      cl.pay(s)
    case cl.GPlaced{+v}:
      cl.placed(s, v)
    case cl.GPlacedFail{}:
      (S.cs.oErr.to(S.cs.oBusy.to(s, False{}), "No se pudo registrar el pedido. Revisa los datos e inténtalo de nuevo."), [])
    case cl.GLogin{+a}:
      (s, [M.cm.host("", "go", "/api/auth/" ++ a ++ "/login")])
    case cl.GLogout{}:
      (s, [M.cm.post("loggedout", "/api/logout", "")])
    case cl.GLoggedOut{}:
      (S.cs.user.to(s, None{}), [])
    case cl.GMine{+v}:
      (S.cs.mine.to(s, M.cm.summaries(v)), [])
    case cl.GTick{}:
      (s, [M.cm.get("status", "/api/orders/" ++ cl.pago.ref(S.cs.start(s)) ++ "/status"), W.After{"tick", 3000}])
    case cl.GStatus{+v}:
      (S.cs.status.to(s, M.cm.status(v)), [])
    case cl.GStatusFail{}:
      (S.cs.status.to(s, None{}), [])
    case cl.GOther{}:
      (s, [])

def cl.update(s: S.cs.S, i: W.Input) -> S.cs.S & List<&2, W.Effect>:
  match i:
    case W.Input{at, +tag, +v}:
      cl.apply(s, cl.route(cl.routes(), tag, v))

def cl.view(s: S.cs.S) -> W.Html:
  V.cv.view(s)

def step(s: S.cs.S, i: W.Input) -> S.cs.S & W.Out:
  W.app.step(~S.cs.S, ~cl.update, ~cl.view, s, i)
