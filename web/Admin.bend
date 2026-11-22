import Base
import ../shared/Types.bend as T
import ./Common.bend as M
import ./AdminTypes.bend as K
import ./AdminState.bend as S
import ./AdminView.bend as V
import ../../bend-text/Text.bend as X
import ../../bend-frp/Web.bend as W

# directo's admin (frontend/admin) as a bend-frp app: its state a fold of
# the page's inputs (`ad.update`), its view a function of the state
# (AdminView.bend). What it means is admin/Main.hs's workflow (loading, the
# login, the panel; the panel built afresh on each sign-in) and each tab's
# Dynamics: the lists as last read (read again after a change), the orders
# picked and their details, the product form.
#
# Every def is prefixed `ad.` (a program's defs share one namespace).

def ad.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def ad.when(-A: Type, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def init() -> S.as.S:
  S.as.init()

# Inputs
# ------

type ad.G is Data:
  ad.GStart{}
  ad.GMe{+ok: Bool}
  ad.GPw{+v: String}
  ad.GLogin{}
  ad.GLogged{+ok: Bool}
  ad.GTab{+a: String}
  ad.GLogout{}
  ad.GOut{}
  ad.GDash{+v: String}
  ad.GOrders{+v: String}
  ad.GFilter{+v: String}
  ad.GBoard{+b: String, +a: String, +v: String}
  ad.GProducts{+v: String}
  ad.GEdit{+a: String}
  ad.GPf{+a: String, +v: String}
  ad.GActive{}
  ad.GSave{}
  ad.GSaved{+ok: Bool}
  ad.GDel{}
  ad.GMutated{}
  ad.GCustomers{+v: String}
  ad.GCust{+a: String}
  ad.GHistory{+v: String}
  ad.GMessages{+v: String}
  ad.GRead{+a: String}
  ad.GOther{}

# A tag goes to the first route whose name begins it: a longer name goes
# before a shorter one it begins with ("messages" before "me").
type ad.R is Type:
  ad.R{p: String, mk: String -> String -> ad.G}

def ad.routes() -> List<&1, ad.R>:
  [ad.R{"start", a => v => ad.GStart{}},
   ad.R{"messages:failed", a => v => ad.GMessages{""}}, ad.R{"messages", a => v => ad.GMessages{v}},
   ad.R{"me:failed", a => v => ad.GMe{False{}}}, ad.R{"me", a => v => ad.GMe{True{}}},
   ad.R{"pw", a => v => ad.GPw{v}},
   ad.R{"logged:failed", a => v => ad.GLogged{False{}}}, ad.R{"logged", a => v => ad.GLogged{True{}}},
   ad.R{"login", a => v => ad.GLogin{}},
   ad.R{"tab:", a => v => ad.GTab{a}}, ad.R{"logout", a => v => ad.GLogout{}}, ad.R{"out", a => v => ad.GOut{}},
   ad.R{"dash:failed", a => v => ad.GDash{""}}, ad.R{"dash", a => v => ad.GDash{v}},
   ad.R{"orders:failed", a => v => ad.GOrders{""}}, ad.R{"orders", a => v => ad.GOrders{v}},
   ad.R{"filter", a => v => ad.GFilter{v}},
   ad.R{"bd:", a => v => ad.GBoard{"bd:", a, v}}, ad.R{"bp:", a => v => ad.GBoard{"bp:", a, v}}, ad.R{"bc:", a => v => ad.GBoard{"bc:", a, v}},
   ad.R{"products:failed", a => v => ad.GProducts{""}}, ad.R{"products", a => v => ad.GProducts{v}},
   ad.R{"edit:", a => v => ad.GEdit{a}}, ad.R{"pf:", a => v => ad.GPf{a, v}}, ad.R{"pactive", a => v => ad.GActive{}},
   ad.R{"psaved:failed", a => v => ad.GSaved{False{}}}, ad.R{"psaved", a => v => ad.GSaved{True{}}},
   ad.R{"psave", a => v => ad.GSave{}}, ad.R{"pdeleted", a => v => ad.GMutated{}}, ad.R{"pdel", a => v => ad.GDel{}},
   ad.R{"customers:failed", a => v => ad.GCustomers{""}}, ad.R{"customers", a => v => ad.GCustomers{v}},
   ad.R{"cust:", a => v => ad.GCust{a}},
   ad.R{"history:failed", a => v => ad.GHistory{""}}, ad.R{"history", a => v => ad.GHistory{v}},
   ad.R{"readdone", a => v => ad.GMessages{"again"}}, ad.R{"read:", a => v => ad.GRead{a}}]

def ad.route.if(hit: Bool, +tag: String, +p: String, +v: String, mk: String -> String -> ad.G, more: Unit -> ad.G) -> ad.G:
  match hit:
    case True{}:
      mk(String.drop(tag, String.length(p)), v)
    case False{}:
      more(Unit{})

def ad.route.at(+p: String, mk: String -> String -> ad.G, +tag: String, +v: String, more: Unit -> ad.G) -> ad.G:
  ad.route.if(String.starts_with(tag, p), tag, p, v, mk, more)

def ad.route(rs: List<&1, ad.R>, +tag: String, +v: String) -> ad.G:
  match rs:
    case Nil{}:
      ad.GOther{}
    case Con{ad.R{p, mk}, t}:
      ad.route.at(p, mk, tag, v, u => ad.route(t, tag, v))

# Small things
# ------------

def ad.int.of(+s: String) -> Maybe<&2, Nat>:
  ad.if(Maybe<&2, Nat>, Bool.not(String.is_empty(s)) && Nat.is_le(String.length(s), 14n) && X.tx.digits(s), u => Nat.read(s), u => None{})

# readInt: a whole number (the text stripped, digits only)
def ad.int(+t: String) -> Maybe<&2, Nat>:
  ad.int.of(String.trim(t))

def ad.price.chars(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, +t}:
      ad.if(String, U32.is_eq(c, 36) || U32.is_eq(c, 44) || U32.is_eq(c, 32), u => ad.price.chars(t), u => SCon{Chr{c}, ad.price.chars(t)})

def ad.price.two(mw: Maybe<&2, Nat>, mf: Maybe<&2, Nat>) -> Nat:
  match mw mf:
    case Some{w} Some{f}:
      Nat.add(Nat.mul(w, 100n), f)
    case x y:
      0n

def ad.price.at(t: X.tx.Two) -> Nat:
  match t:
    case X.tx.Two{whole, frac}:
      ad.price.two(ad.int(whole), ad.int(String.take(String.drop(frac, 1n) ++ "00", 2n)))

# priceToCents: "$1,234.50", "1234.5" and "1234" are all read; else 0
def ad.price(+t: String) -> Nat:
  ad.price.at(X.tx.break.on(".", ad.price.chars(t)))

def ad.mtext(+s: String) -> Maybe<&2, String>:
  T.ty.nonempty(s)

def ad.id.of(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      id

def ad.find.at(hit: Bool, p: T.ty.Product, more: Unit -> Maybe<&2, T.ty.Product>) -> Maybe<&2, T.ty.Product>:
  match hit:
    case True{}:
      Some{p}
    case False{}:
      more(Unit{})

def ad.find(ps: List<&2, T.ty.Product>, +i: Nat) -> Maybe<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      None{}
    case Con{+p, rest}:
      ad.find.at(Nat.is_eq(ad.id.of(p), i), p, u => ad.find(rest, i))

def ad.nat(+s: String) -> Nat:
  Maybe.default(&2, Nat, ad.int.of(s), 0n)

# The panel, afresh: every tab's lists asked for
def ad.panel() -> S.as.S & List<&2, W.Effect>:
  (S.as.screen.to(S.as.init(), 2n),
   [M.cm.get("dash", "/api/admin/orders"), M.cm.get("orders", "/api/admin/orders"), M.cm.get("products", "/api/admin/products"),
    M.cm.get("customers", "/api/admin/customers"), M.cm.get("messages", "/api/admin/messages")])

def ad.login.screen() -> S.as.S:
  S.as.screen.to(S.as.init(), 1n)

# The orders boards
# -----------------

def ad.board.get(+s: S.as.S, +b: String) -> K.ak.Board:
  ad.if(K.ak.Board, String.eq(b, "bd:"), u => S.as.bD(s), u => ad.if(K.ak.Board, String.eq(b, "bp:"), v => S.as.bP(s), v => S.as.bC(s)))

def ad.board.set(+s: S.as.S, +b: String, +x: K.ak.Board) -> S.as.S:
  ad.if(S.as.S, String.eq(b, "bd:"), u => S.as.bD.to(s, x), u => ad.if(S.as.S, String.eq(b, "bp:"), v => S.as.bP.to(s, x), v => S.as.bC.to(s, x)))

def ad.order.url(+i: Nat) -> String:
  "/api/admin/orders/" ++ Nat.show(i)

def ad.detail.get(+b: String, m: Maybe<&2, Nat>) -> List<&2, W.Effect>:
  match m:
    case None{}:
      []
    case Some{+i}:
      [M.cm.get(b ++ "detail", ad.order.url(i))]

def ad.pedidos.url(+f: String) -> String:
  ad.if(String, String.eq(f, "todos"), u => "/api/admin/orders", u => "/api/admin/orders?status=" ++ f)

# after a change made on a board: its detail read again, and (dashboard,
# pedidos) its list
def ad.done(+s: S.as.S, +b: String) -> List<&2, W.Effect>:
  List.append(&2, W.Effect, ad.detail.get(b, K.ak.board.sel(ad.board.get(s, b))),
    ad.if(List<&2, W.Effect>, String.eq(b, "bd:"), u => [M.cm.get("dash", "/api/admin/orders")],
      u => ad.if(List<&2, W.Effect>, String.eq(b, "bp:"), v => [M.cm.get("orders", ad.pedidos.url(S.as.filter(s)))], v => [])))

def ad.sel.id(m: Maybe<&2, T.ty.Detail>) -> String:
  match m:
    case Some{T.ty.Detail{T.ty.Summary{id, ref, st, customer, total, waybill, created}, e, p, a, ls, ms, mp}}:
      Nat.show(id)
    case x:
      ""

# the order on show (the detail's)
def ad.shown(+s: S.as.S, +b: String) -> String:
  ad.sel.id(K.ak.board.detail(ad.board.get(s, b)))

def ad.ship(+s: S.as.S, +b: String) -> S.as.S & List<&2, W.Effect>:
  ad.when(S.as.S & List<&2, W.Effect>, M.cm.filled(K.ak.board.waybill(ad.board.get(s, b))),
    u => (s, [M.cm.post(b ++ "done", "/api/admin/orders/" ++ ad.shown(s, b) ++ "/ship", M.cm.ship.json(String.trim(K.ak.board.waybill(ad.board.get(s, b)))))]),
    u => (s, []))

def ad.guia.of(m: Maybe<&2, T.ty.Guia>) -> String:
  match m:
    case None{}:
      ""
    case Some{g}:
      V.av.guia.text(g)

def ad.guia.text(+s: S.as.S, +b: String) -> String:
  ad.guia.of(K.ak.board.guia(ad.board.get(s, b)))

def ad.board(+s: S.as.S, +b: String, +a: String, +v: String) -> S.as.S & List<&2, W.Effect>:
  ad.when(S.as.S & List<&2, W.Effect>, String.starts_with(a, "sel:"),
    u => (ad.board.set(s, b, K.ak.board.pick(ad.board.get(s, b), ad.nat(String.drop(a, 4n)))), [M.cm.get(b ++ "detail", ad.order.url(ad.nat(String.drop(a, 4n))))]),
  u => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "detail"), w => (ad.board.set(s, b, K.ak.board.read(ad.board.get(s, b), M.cm.detail(v))), []),
  w => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "detail:failed"), x => (ad.board.set(s, b, K.ak.board.read(ad.board.get(s, b), None{})), []),
  x => ad.when(S.as.S & List<&2, W.Effect>, String.starts_with(a, "act:"),
    y => (s, [M.cm.post(b ++ "done", "/api/admin/orders/" ++ ad.shown(s, b) ++ "/" ++ String.drop(a, 4n), "")]),
  y => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "ship"), z => ad.ship(s, b),
  z => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "wb"), c => (ad.board.set(s, b, K.ak.board.typed(ad.board.get(s, b), v)), []),
  c => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "done"), d => (s, ad.done(s, b)),
  d => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "guia"), e => (s, [M.cm.get(b ++ "guiad", "/api/admin/orders/" ++ ad.shown(s, b) ++ "/guia")]),
  e => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "guiad"), f => (ad.board.set(s, b, K.ak.board.sheet(ad.board.get(s, b), M.cm.guia(v))), []),
  f => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "guiad:failed"), g => (ad.board.set(s, b, K.ak.board.sheet(ad.board.get(s, b), None{})), []),
  g => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "print"), h => (s, [M.cm.host("", "print", "")]),
  h => ad.when(S.as.S & List<&2, W.Effect>, String.eq(a, "copy"), i => (s, [M.cm.host("", "copy", ad.guia.text(s, b))]),
  i => (s, [])))))))))))))

# The product form
# ----------------

def ad.weight.text(m: Maybe<&2, Nat>) -> String:
  match m:
    case None{}:
      ""
    case Some{w}:
      Nat.show(w)

def ad.form.of(m: Maybe<&2, T.ty.Product>) -> K.ak.Form:
  match m:
    case None{}:
      K.ak.Form{"", "", "", "", "Otros", "", "0", "", "", True{}}
    case Some{T.ty.Product{id, sku, slug, name, cat, brand, +price, +stock, weight, image, active}}:
      K.ak.Form{sku, slug, name, brand, T.ty.cat.name(cat), M.cm.mxn.text(price), Nat.show(stock), ad.weight.text(weight),
        Maybe.default(&2, String, image, ""), active}

# a product to edit (or none: a new one): the form as productForm starts it
def ad.edit(+s: S.as.S, m: Maybe<&2, T.ty.Product>) -> S.as.S:
  match m:
    case None{}:
      S.as.pErr.to(S.as.form.to(S.as.edit.to(s, None{}), ad.form.of(None{})), "")
    case Some{+p}:
      S.as.pErr.to(S.as.form.to(S.as.edit.to(s, Some{p}), ad.form.of(Some{p})), "")

def ad.pf(f: K.ak.Form, +k: String, +v: String) -> K.ak.Form:
  match f:
    case K.ak.Form{sku, slug, name, brand, cat, price, stock, weight, image, active}:
      ad.if(K.ak.Form, String.eq(k, "sku"), u => K.ak.Form{v, slug, name, brand, cat, price, stock, weight, image, active},
      u => ad.if(K.ak.Form, String.eq(k, "slug"), a => K.ak.Form{sku, v, name, brand, cat, price, stock, weight, image, active},
      a => ad.if(K.ak.Form, String.eq(k, "name"), b => K.ak.Form{sku, slug, v, brand, cat, price, stock, weight, image, active},
      b => ad.if(K.ak.Form, String.eq(k, "brand"), c => K.ak.Form{sku, slug, name, v, cat, price, stock, weight, image, active},
      c => ad.if(K.ak.Form, String.eq(k, "cat"), d => K.ak.Form{sku, slug, name, brand, v, price, stock, weight, image, active},
      d => ad.if(K.ak.Form, String.eq(k, "price"), e => K.ak.Form{sku, slug, name, brand, cat, v, stock, weight, image, active},
      e => ad.if(K.ak.Form, String.eq(k, "stock"), g => K.ak.Form{sku, slug, name, brand, cat, price, v, weight, image, active},
      g => ad.if(K.ak.Form, String.eq(k, "weight"), h => K.ak.Form{sku, slug, name, brand, cat, price, stock, v, image, active},
      h => ad.if(K.ak.Form, String.eq(k, "image"), i => K.ak.Form{sku, slug, name, brand, cat, price, stock, weight, v, active},
      i => K.ak.Form{sku, slug, name, brand, cat, price, stock, weight, image, active})))))))))

def ad.toggle(f: K.ak.Form) -> K.ak.Form:
  match f:
    case K.ak.Form{sku, slug, name, brand, cat, price, stock, weight, image, active}:
      K.ak.Form{sku, slug, name, brand, cat, price, stock, weight, image, Bool.not(active)}

# mkInput: the form's text as a ProductInput's JSON
def ad.input(f: K.ak.Form) -> String:
  match f:
    case K.ak.Form{sku, slug, name, brand, +cat, price, stock, weight, image, active}:
      M.cm.pinput.json(String.trim(sku), String.trim(slug), String.trim(name), Maybe.default(&2, T.ty.Cat, T.ty.cat.read(cat), T.ty.Otros{}),
        String.trim(brand), ad.price(price), Maybe.default(&2, Nat, ad.int(stock), 0n), ad.int(weight), ad.mtext(image), active)

def ad.save.req(m: Maybe<&2, T.ty.Product>, +body: String) -> W.Effect:
  match m:
    case None{}:
      M.cm.post("psaved", "/api/admin/products", body)
    case Some{p}:
      M.cm.put("psaved", "/api/admin/products/" ++ Nat.show(ad.id.of(p)), body)

def ad.del.req(m: Maybe<&2, T.ty.Product>) -> List<&2, W.Effect>:
  match m:
    case None{}:
      []
    case Some{p}:
      [M.cm.del("pdeleted", "/api/admin/products/" ++ Nat.show(ad.id.of(p)))]

# a product saved or taken off: the list read again, the form a new one's
def ad.mutated(+s: S.as.S) -> S.as.S & List<&2, W.Effect>:
  (ad.edit(s, None{}), [M.cm.get("products", "/api/admin/products")])

def ad.cust.email(c: T.ty.Customer) -> String:
  match c:
    case T.ty.Customer{e, n, p, a, k, sp, l}:
      e

def ad.cust.at(hit: Bool, c: T.ty.Customer, more: Unit -> Maybe<&2, T.ty.Customer>) -> Maybe<&2, T.ty.Customer>:
  match hit:
    case True{}:
      Some{c}
    case False{}:
      more(Unit{})

def ad.cust.find(cs: List<&2, T.ty.Customer>, +e: String) -> Maybe<&2, T.ty.Customer>:
  match cs:
    case Nil{}:
      None{}
    case Con{+c, rest}:
      ad.cust.at(String.eq(ad.cust.email(c), e), c, u => ad.cust.find(rest, e))

# Folding an input
# ----------------

def ad.apply(+s: S.as.S, g: ad.G) -> S.as.S & List<&2, W.Effect>:
  match g:
    case ad.GStart{}:
      (s, [M.cm.get("me", "/api/admin/me")])
    case ad.GMe{ok}:
      ad.when(S.as.S & List<&2, W.Effect>, ok, u => ad.panel(), u => (ad.login.screen(), []))
    case ad.GPw{+v}:
      (S.as.pw.to(s, v), [])
    case ad.GLogin{}:
      (s, [M.cm.post("logged", "/api/admin/login", M.cm.login.json(S.as.pw(s)))])
    case ad.GLogged{ok}:
      ad.when(S.as.S & List<&2, W.Effect>, ok, u => ad.panel(), u => (S.as.loginErr.to(s, "Contraseña incorrecta."), []))
    case ad.GTab{+a}:
      (S.as.tab.to(s, ad.nat(a)), [])
    case ad.GLogout{}:
      (s, [M.cm.post("out", "/api/admin/logout", "")])
    case ad.GOut{}:
      (ad.login.screen(), [])
    case ad.GDash{+v}:
      (S.as.dash.to(s, M.cm.summaries(v)), [])
    case ad.GOrders{+v}:
      (S.as.orders.to(s, M.cm.summaries(v)), [])
    case ad.GFilter{+v}:
      (S.as.filter.to(s, v), [M.cm.get("orders", ad.pedidos.url(v))])
    case ad.GBoard{+b, +a, +v}:
      ad.board(s, b, a, v)
    case ad.GProducts{+v}:
      (S.as.products.to(s, M.cm.products(v)), [])
    case ad.GEdit{+a}:
      (ad.edit(s, ad.find(S.as.products(s), ad.nat(a))), [])
    case ad.GPf{+a, +v}:
      (S.as.form.to(s, ad.pf(S.as.form(s), a, v)), [])
    case ad.GActive{}:
      (S.as.form.to(s, ad.toggle(S.as.form(s))), [])
    case ad.GSave{}:
      (S.as.pErr.to(s, ""), [ad.save.req(S.as.edit(s), ad.input(S.as.form(s)))])
    case ad.GSaved{ok}:
      ad.when(S.as.S & List<&2, W.Effect>, ok, u => ad.mutated(s), u => (S.as.pErr.to(s, "No se pudo guardar (verifica los campos)."), []))
    case ad.GDel{}:
      (s, ad.del.req(S.as.edit(s)))
    case ad.GMutated{}:
      ad.mutated(s)
    case ad.GCustomers{+v}:
      (S.as.customers.to(s, M.cm.customers(v)), [])
    case ad.GCust{+a}:
      (S.as.bC.to(S.as.history.to(S.as.cust.to(s, ad.cust.find(S.as.customers(s), a)), []), K.ak.board()),
       [M.cm.get("history", "/api/admin/customers/" ++ a ++ "/orders")])
    case ad.GHistory{+v}:
      (S.as.history.to(s, M.cm.summaries(v)), [])
    case ad.GMessages{+v}:
      ad.when(S.as.S & List<&2, W.Effect>, String.eq(v, "again"), u => (s, [M.cm.get("messages", "/api/admin/messages")]),
        u => (S.as.messages.to(s, M.cm.messages(v)), []))
    case ad.GRead{+a}:
      (s, [M.cm.post("readdone", "/api/admin/messages/" ++ a ++ "/read", "")])
    case ad.GOther{}:
      (s, [])

def ad.update(s: S.as.S, i: W.Input) -> S.as.S & List<&2, W.Effect>:
  match i:
    case W.Input{at, +tag, +v}:
      ad.apply(s, ad.route(ad.routes(), tag, v))

def ad.view(s: S.as.S) -> W.Html:
  V.av.view(s)

def step(s: S.as.S, i: W.Input) -> S.as.S & W.Out:
  W.app.step(~S.as.S, ~ad.update, ~ad.view, s, i)
