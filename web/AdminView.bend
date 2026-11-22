import Base
import ../shared/Types.bend as T
import ./Common.bend as M
import ./AdminTypes.bend as K
import ./AdminState.bend as S
import ../../bend-frp/Web.bend as W

# AdminView: what the admin shows, a function of its state: loading, the
# login, or the panel (its bar and the tab shown: admin/Main.hs keeps the
# five mounted and hides four; here only the one shown is built).
#
# Every def is prefixed `av.` (a program's defs share one namespace).

def av.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def av.t(s: String) -> W.Html:
  W.text(s)

def av.h2(+s: String) -> W.Html:
  M.cm.el("h2", "h2", [av.t(s)])

def av.kpi(+label: String, +v: String) -> W.Html:
  M.cm.el("div", "kpi", [M.cm.el("div", "n", [av.t(v)]), M.cm.el("div", "l", [av.t(label)])])

def av.td(+c: String, +s: String) -> W.Html:
  M.cm.el("td", c, [av.t(s)])

def av.td0(+s: String) -> W.Html:
  W.el("td", [], [av.t(s)])

# Counting
# --------

def av.st.in(+s: T.ty.St, sts: List<&2, T.ty.St>) -> Bool:
  match sts:
    case Nil{}:
      False{}
    case Con{x, rest}:
      T.ty.st.eq(s, x) || av.st.in(s, rest)

def av.sum.st(s: T.ty.Summary) -> T.ty.St:
  match s:
    case T.ty.Summary{id, ref, st, customer, total, waybill, created}:
      st

def av.sum.total(s: T.ty.Summary) -> Nat:
  match s:
    case T.ty.Summary{id, ref, st, customer, total, waybill, created}:
      total

def av.tally.at(hit: Bool, +n: Nat) -> Nat:
  match hit:
    case True{}:
      Nat.add(n, 1n)
    case False{}:
      n

# how many orders are in these states
def av.tally(os: List<&2, T.ty.Summary>, +sts: List<&2, T.ty.St>) -> Nat:
  match os:
    case Nil{}:
      0n
    case Con{+o, rest}:
      av.tally.at(av.st.in(av.sum.st(o), sts), av.tally(rest, sts))

def av.cobrado.at(hit: Bool, +n: Nat, +t: Nat) -> Nat:
  match hit:
    case True{}:
      Nat.add(n, t)
    case False{}:
      n

def av.cobrado(os: List<&2, T.ty.Summary>) -> Nat:
  match os:
    case Nil{}:
      0n
    case Con{+o, rest}:
      av.cobrado.at(av.st.in(av.sum.st(o), [T.ty.Paid{}, T.ty.Shipped{}, T.ty.Completed{}]), av.cobrado(rest), av.sum.total(o))

def av.queue.at(keep: Bool, o: T.ty.Summary, rest: List<&2, T.ty.Summary>) -> List<&2, T.ty.Summary>:
  match keep:
    case True{}:
      o <> rest
    case False{}:
      rest

# what the store still owes (not yet shipped, or shipped but not closed)
def av.queue(os: List<&2, T.ty.Summary>) -> List<&2, T.ty.Summary>:
  match os:
    case Nil{}:
      []
    case Con{+o, rest}:
      av.queue.at(av.st.in(av.sum.st(o), [T.ty.Created{}, T.ty.PendingPayment{}, T.ty.Paid{}, T.ty.Shipped{}]), o, av.queue(rest))

# An orders board (ordersBoard, orderDetail, guiaSection)
# -------------------------------------------------------

def av.order.row(+b: String, o: T.ty.Summary) -> W.Html:
  match o:
    case T.ty.Summary{id, ref, st, customer, total, waybill, created}:
      W.el("tr", [],
        [M.cm.el("td", "mono", [W.el("strong", [], [av.t(ref)])]),
         av.td0(M.cm.day(created)), av.td0(customer), av.td("mono", M.cm.mxn(total)),
         W.el("td", [], [M.cm.badge(st)]),
         av.td("mono", Maybe.default(&2, String, waybill, "—")),
         W.el("td", [], [M.cm.btn("pill", b ++ "sel:" ++ Nat.show(id), [av.t("Ver")])])])

def av.order.rows(+b: String, os: List<&2, T.ty.Summary>) -> List<&2, W.Html>:
  match os:
    case Nil{}:
      []
    case Con{o, rest}:
      av.order.row(b, o) <> av.order.rows(b, rest)

def av.board.rows(+b: String, os: List<&2, T.ty.Summary>, +none: String) -> List<&2, W.Html>:
  match os:
    case Nil{}:
      [M.cm.empty.row("7", none)]
    case Con{o, rest}:
      av.order.rows(b, Con{o, rest})

def av.refs(m: Maybe<&2, String>) -> List<&2, String>:
  match m:
    case None{}:
      []
    case Some{r}:
      ["Ref: " ++ r]

# addressOneLine
def av.addr(a: T.ty.Addr) -> String:
  match a:
    case T.ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}:
      String.join(List.append(&2, String, [calle ++ " " ++ numero, "Col. " ++ colonia, "CP " ++ cp, ciudad, estado], av.refs(refs)), ", ")

def av.line.row(l: T.ty.Line) -> W.Html:
  match l:
    case T.ty.Line{n, s, +q, +p, w}:
      W.el("tr", [], [av.td("mono", s), av.td0(n), av.td("mono", Nat.show(q)), av.td("mono", M.cm.mxn(p)), av.td("mono", M.cm.mxn(Nat.mul(p, q)))])

def av.line.rows(ls: List<&2, T.ty.Line>) -> List<&2, W.Html>:
  match ls:
    case Nil{}:
      []
    case Con{l, rest}:
      av.line.row(l) <> av.line.rows(rest)

def av.pago.id(m: Maybe<&2, String>) -> String:
  match m:
    case None{}:
      ""
    case Some{p}:
      " · " ++ p

def av.pago(ms: Maybe<&2, String>, mp: Maybe<&2, String>) -> String:
  Maybe.default(&2, String, ms, "—") ++ av.pago.id(mp)

def av.when(b: Bool, h: Unit -> W.Html) -> List<&2, W.Html>:
  match b:
    case True{}:
      [h(Unit{})]
    case False{}:
      []

def av.whens(b: Bool, h: Unit -> List<&2, W.Html>) -> List<&2, W.Html>:
  match b:
    case True{}:
      h(Unit{})
    case False{}:
      []

def av.drop0(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, +t}:
      av.if(String, U32.is_eq(c, 48), u => av.drop0(t), u => SCon{Chr{c}, t})

def av.trim0(s: String) -> String:
  String.reverse(av.drop0(String.reverse(s)))

# Haskell's show of grams / 1000 as a Double (0.5, 1.25, 12.0; under 0.1
# with an exponent: 5.0e-2)
def av.kg.frac(+r: Nat) -> String:
  av.trim0(String.drop(Nat.show(Nat.add(r, 1000n)), 1n))

def av.kg.exp(+ds: String, +e: Nat) -> String:
  String.take(ds, 1n) ++ "." ++ av.if(String, Nat.is_eq(String.length(ds), 1n), u => "0", u => String.drop(ds, 1n)) ++ "e-" ++ Nat.show(e)

def av.kg.small(+g: Nat) -> String:
  av.kg.exp(av.trim0(Nat.show(g)), av.if(Nat, Nat.is_lt(g, 10n), u => 3n, u => 2n))

def av.kg.qr(qr: Nat & Nat) -> String:
  match qr:
    case (q, +r):
      Nat.show(q) ++ "." ++ av.if(String, Nat.is_eq(r, 0n), u => "0", u => av.kg.frac(r))

def av.kg(+g: Nat) -> String:
  av.if(String, Nat.is_eq(g, 0n), u => "0.0",
    u => av.if(String, Nat.is_lt(g, 100n), v => av.kg.small(g), v => av.kg.qr(Nat.divmod(g, 1000n))))

def av.items.lines(ls: List<&2, T.ty.Line>) -> List<&2, String>:
  match ls:
    case Nil{}:
      []
    case Con{T.ty.Line{n, s, q, p, w}, rest}:
      ("  " ++ Nat.show(q) ++ " × " ++ n ++ " (" ++ s ++ ")") <> av.items.lines(rest)

def av.unlines(ls: List<&2, String>) -> String:
  match ls:
    case Nil{}:
      ""
    case Con{l, rest}:
      l ++ "\n" ++ av.unlines(rest)

# guiaText
def av.guia.text(g: T.ty.Guia) -> String:
  match g:
    case T.ty.Guia{ref, name, phone, a, ls, w, v}:
      av.unlines(List.append(&2, String,
        List.append(&2, String,
          ["═══ GUÍA DE ENVÍO DHL — DIRECTO ═══", "", "Referencia:      " ++ ref, "", "── REMITENTE ──", T.ty.store.name()],
          T.ty.store.address()),
        List.append(&2, String,
          ["Tel: " ++ T.ty.store.phone(), "", "── DESTINATARIO ──", name, av.addr(a), "Tel: " ++ phone, "", "── CONTENIDO ──"],
          List.append(&2, String, av.items.lines(ls),
            ["", "Peso estimado:   " ++ av.kg(w) ++ " kg", "Valor declarado: " ++ M.cm.mxn(v)]))))

def av.guia.of(+b: String, m: Maybe<&2, T.ty.Guia>) -> List<&2, W.Html>:
  match m:
    case None{}:
      []
    case Some{g}:
      [M.cm.el("div", "guia", [av.t(av.guia.text(g))]),
       M.cm.el("div", "rowbtns noprint", [M.cm.button(b ++ "print", [av.t("Imprimir")]), M.cm.button(b ++ "copy", [av.t("Copiar")])])]

def av.guia.section(+b: String, +st: T.ty.St, +bd: K.ak.Board) -> List<&2, W.Html>:
  av.whens(av.st.in(st, [T.ty.Paid{}, T.ty.Shipped{}, T.ty.Completed{}]),
    u => M.cm.el("div", "rowbtns", [M.cm.button(b ++ "guia", [av.t("Generar guía DHL")])]) <> av.guia.of(b, K.ak.board.guia(bd)))

def av.actions(+b: String, +st: T.ty.St, +wb: String) -> List<&2, W.Html>:
  List.append(&2, W.Html, av.when(av.st.in(st, [T.ty.Created{}, T.ty.PendingPayment{}]), u => M.cm.button(b ++ "act:mark-paid", [av.t("Marcar pagado")])),
  List.append(&2, W.Html, av.when(T.ty.st.eq(st, T.ty.Paid{}), u => M.cm.button(b ++ "ship", [av.t("Marcar enviado")])),
  List.append(&2, W.Html, av.when(T.ty.st.eq(st, T.ty.Shipped{}), u => M.cm.button(b ++ "act:complete", [av.t("Completar")])),
    av.when(av.st.in(st, [T.ty.Created{}, T.ty.PendingPayment{}, T.ty.Paid{}]), u => M.cm.button(b ++ "act:cancel", [av.t("Cancelar pedido")])))))

def av.detail.of(+b: String, d: T.ty.Detail, +bd: K.ak.Board) -> W.Html:
  match d:
    case T.ty.Detail{T.ty.Summary{id, ref, +st, customer, total, waybill, created}, e, p, a, ls, ms, mp}:
      M.cm.el("div", "panel",
        List.append(&2, W.Html,
          [M.cm.el("h2", "h2", [av.t("Pedido " ++ ref ++ " — "), M.cm.badge(st)]),
           M.cm.el("div", "formgrid",
             [M.cm.el("div", "field", [W.el("label", [], [av.t("Cliente")]), W.el("div", [], [av.t(customer)]), M.cm.el("div", "muted", [av.t(e ++ " · " ++ p)])]),
              M.cm.el("div", "field", [W.el("label", [], [av.t("Dirección de entrega")]), W.el("div", [], [av.t(av.addr(a))])]),
              M.cm.el("div", "field", [W.el("label", [], [av.t("Pago")]), W.el("div", [], [av.t(av.pago(ms, mp))])])]),
           W.el("table", [], [M.cm.head(["SKU", "Producto", "Cantidad", "Precio unitario", "Importe"]), W.el("tbody", [], av.line.rows(ls))]),
           M.cm.el("div", "total", [av.t("Total: "), W.el("b", [], [av.t(M.cm.mxn(total))])])],
          List.append(&2, W.Html,
            av.when(T.ty.st.eq(st, T.ty.Paid{}),
              u => M.cm.field("Número de guía DHL (al enviar)", [W.Prop{"placeholder", "p. ej. 1234567890"}], K.ak.board.waybill(bd), b ++ "wb")),
            M.cm.el("div", "rowbtns", av.actions(b, st, K.ak.board.waybill(bd))) <> av.guia.section(b, st, bd))))

def av.detail.m(+b: String, m: Maybe<&2, T.ty.Detail>, +bd: K.ak.Board) -> W.Html:
  match m:
    case None{}:
      M.cm.el("p", "muted", [av.t("Selecciona un pedido para ver el detalle.")])
    case Some{d}:
      av.detail.of(b, d, bd)

def av.detail(+b: String, +bd: K.ak.Board) -> W.Html:
  av.detail.m(b, K.ak.board.detail(bd), bd)

# a board: its table, then the detail (b: its tags' prefix)
def av.board(+b: String, os: List<&2, T.ty.Summary>, +none: String, +bd: K.ak.Board) -> List<&2, W.Html>:
  [W.el("table", [], [M.cm.head(["Pedido", "Fecha", "Cliente", "Total", "Estado", "Guía DHL", ""]), W.el("tbody", [], av.board.rows(b, os, none))]),
   av.detail(b, bd)]

# Dashboard
# ---------

def av.dashboard(+s: S.as.S) -> List<&2, W.Html>:
  List.append(&2, W.Html,
    [M.cm.el("div", "kpis",
       [av.kpi("Por enviar (pagados)", Nat.show(av.tally(S.as.dash(s), [T.ty.Paid{}]))),
        av.kpi("Pago pendiente", Nat.show(av.tally(S.as.dash(s), [T.ty.Created{}, T.ty.PendingPayment{}]))),
        av.kpi("En tránsito", Nat.show(av.tally(S.as.dash(s), [T.ty.Shipped{}]))),
        av.kpi("Cobrado (MXN)", M.cm.mxn.text(av.cobrado(S.as.dash(s))))]),
     av.h2("Pedidos en proceso"),
     M.cm.el("p", "muted", [av.t("Pedidos que aún requieren acción: confirmar pago, generar guía y enviar, o cerrar la entrega.")])],
    av.board("bd:", av.queue(S.as.dash(s)), "Nada pendiente. Todos los pedidos están completados.", S.as.bD(s)))

# Pedidos
# -------

# An option, picked when it is the select's value: a select is made before
# its options, so its own value (a property) does not pick one when it is
# first built (the browser picks the first); its option's `selected` does
# (a property too: no attribute is written, as Reflex writes none).
def av.option(+v: String, +label: String, +sel: String) -> W.Html:
  W.el("option", av.if(List<&2, W.Attr>, String.eq(v, sel), u => [W.Prop{"value", v}, W.Prop{"selected", "true"}], u => [W.Prop{"value", v}]), [av.t(label)])

def av.st.options(sts: List<&2, T.ty.St>, +sel: String) -> List<&2, W.Html>:
  match sts:
    case Nil{}:
      []
    case Con{+x, rest}:
      av.option(T.ty.st.db(x), T.ty.st.label(x), sel) <> av.st.options(rest, sel)

def av.pedidos(+s: S.as.S) -> List<&2, W.Html>:
  M.cm.el("div", "controls",
    [W.el("span", [], [av.t("Filtrar por estado:")]),
     W.el("select", [W.Prop{"value", S.as.filter(s)}, W.On{"change", "filter"}],
       av.option("todos", "Todos", S.as.filter(s)) <> av.st.options(T.ty.sts(), S.as.filter(s)))])
  <> av.board("bp:", S.as.orders(s), "Sin pedidos.", S.as.bP(s))

# Productos
# ---------

def av.prod.active(p: T.ty.Product) -> Bool:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      active

def av.prod.stock(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      stock

def av.actives(ps: List<&2, T.ty.Product>) -> Nat:
  match ps:
    case Nil{}:
      0n
    case Con{+p, rest}:
      av.tally.at(av.prod.active(p), av.actives(rest))

def av.pieces.at(on: Bool, +n: Nat, +k: Nat) -> Nat:
  match on:
    case True{}:
      Nat.add(n, k)
    case False{}:
      n

def av.pieces(ps: List<&2, T.ty.Product>) -> Nat:
  match ps:
    case Nil{}:
      0n
    case Con{+p, rest}:
      av.pieces.at(av.prod.active(p), av.pieces(rest), av.prod.stock(p))

def av.prod.row(p: T.ty.Product) -> W.Html:
  match p:
    case T.ty.Product{+id, sku, slug, name, cat, brand, +price, +stock, weight, image, active}:
      W.el("tr", [],
        [av.td("mono", sku), av.td0(name), av.td0(T.ty.cat.label(cat)), av.td0(brand), av.td("mono", M.cm.mxn(price)),
         av.td("mono", Nat.show(stock)), av.td0(av.if(String, active, u => "Sí", u => "No")),
         W.el("td", [], [M.cm.btn("pill", "edit:" ++ Nat.show(id), [av.t("Editar")])])])

def av.prod.rows(ps: List<&2, T.ty.Product>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      av.prod.row(p) <> av.prod.rows(rest)

def av.cat.options(cs: List<&2, T.ty.Cat>, +sel: String) -> List<&2, W.Html>:
  match cs:
    case Nil{}:
      []
    case Con{+c, rest}:
      av.option(T.ty.cat.name(c), T.ty.cat.label(c), sel) <> av.cat.options(rest, sel)

def av.form.title(m: Maybe<&2, T.ty.Product>) -> String:
  match m:
    case None{}:
      "Nuevo producto"
    case Some{T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}}:
      "Editar: " ++ name

def av.form.btns(m: Maybe<&2, T.ty.Product>) -> List<&2, W.Html>:
  match m:
    case None{}:
      [M.cm.btn("cta", "psave", [av.t("Crear producto")])]
    case Some{p}:
      [M.cm.btn("cta", "psave", [av.t("Guardar cambios")]), M.cm.button("pdel", [av.t("Desactivar")])]

# productForm. The checkbox's value is "", set after its type, as Reflex's
# inputElement leaves it (else a checkbox's value reads "on").
def av.form(+s: S.as.S, f: K.ak.Form) -> List<&2, W.Html>:
  match f:
    case K.ak.Form{sku, slug, name, brand, +cat, price, stock, weight, image, active}:
      [av.h2(av.form.title(S.as.edit(s))),
       M.cm.el("div", "formgrid",
         [M.cm.field("SKU", [], sku, "pf:sku"), M.cm.field("Slug (URL)", [], slug, "pf:slug"),
          M.cm.field("Nombre", [], name, "pf:name"), M.cm.field("Marca", [], brand, "pf:brand")]),
       M.cm.el("div", "formgrid",
         [M.cm.el("div", "field", [W.el("label", [], [av.t("Categoría")]),
            W.el("select", [W.Prop{"value", cat}, W.On{"change", "pf:cat"}], av.cat.options(T.ty.cats(), cat))]),
          M.cm.field("Precio (MXN, ej. 495.00)", [], price, "pf:price"), M.cm.field("Stock", [], stock, "pf:stock"),
          M.cm.field("Peso (gramos)", [], weight, "pf:weight")]),
       M.cm.el("div", "formgrid",
         [M.cm.field("Imagen (URL, ej. /static/products/DIR-0001.jpg)", [], image, "pf:image"),
          M.cm.el("div", "field", [W.el("label", [], [av.t("Activo")]),
            W.el("input", [W.Prop{"type", "checkbox"}, W.Prop{"checked", av.if(String, active, u => "checked", u => "")}, W.Prop{"value", ""}, W.On{"change", "pactive"}], [])])]),
       M.cm.el("div", "rowbtns", av.form.btns(S.as.edit(s))),
       M.cm.el("p", "error", [av.t(S.as.pErr(s))])]

def av.productos(+s: S.as.S) -> List<&2, W.Html>:
  [M.cm.el("div", "kpis", [av.kpi("SKUs activos", Nat.show(av.actives(S.as.products(s)))), av.kpi("Piezas en stock", Nat.show(av.pieces(S.as.products(s))))]),
   M.cm.el("div", "panel", av.form(s, S.as.form(s))),
   W.el("table", [], [M.cm.head(["SKU", "Producto", "Categoría", "Marca", "Precio", "Stock", "Activo", ""]), W.el("tbody", [], av.prod.rows(S.as.products(s)))])]

# Clientes
# --------

def av.accounts(cs: List<&2, T.ty.Customer>) -> Nat:
  match cs:
    case Nil{}:
      0n
    case Con{T.ty.Customer{e, n, p, a, c, sp, l}, rest}:
      av.tally.at(a, av.accounts(rest))

def av.cust.row(c: T.ty.Customer) -> W.Html:
  match c:
    case T.ty.Customer{+e, n, +p, a, k, sp, l}:
      W.el("tr", [],
        [W.el("td", [], [W.el("strong", [], [av.t(n)])]), av.td0(e),
         av.td("mono", av.if(String, String.is_empty(p), u => "—", u => p)), av.td("mono", Nat.show(k)), av.td("mono", M.cm.mxn(sp)),
         av.td0(M.cm.day(l)),
         W.el("td", [], av.when(a, u => M.cm.el("span", "badge paid", [av.t("Cuenta")]))),
         W.el("td", [], [M.cm.btn("pill", "cust:" ++ e, [av.t("Historial")])])])

def av.cust.rows(cs: List<&2, T.ty.Customer>) -> List<&2, W.Html>:
  match cs:
    case Nil{}:
      []
    case Con{c, rest}:
      av.cust.row(c) <> av.cust.rows(rest)

def av.cust.body(cs: List<&2, T.ty.Customer>) -> List<&2, W.Html>:
  match cs:
    case Nil{}:
      [M.cm.empty.row("8", "Aún no hay clientes: aparecerán con su primer pedido.")]
    case Con{c, rest}:
      av.cust.rows(Con{c, rest})

def av.history(+s: S.as.S, m: Maybe<&2, T.ty.Customer>) -> List<&2, W.Html>:
  match m:
    case None{}:
      [M.cm.el("p", "muted", [av.t("Selecciona un cliente para ver su historial de compras.")])]
    case Some{T.ty.Customer{e, n, p, a, k, sp, l}}:
      av.h2("Historial de " ++ n ++ " (" ++ e ++ ")") <> av.board("bc:", S.as.history(s), "Sin pedidos registrados.", S.as.bC(s))

def av.clientes(+s: S.as.S) -> List<&2, W.Html>:
  List.append(&2, W.Html,
    [M.cm.el("div", "kpis", [av.kpi("Clientes", Nat.show(List.length(&2, T.ty.Customer, S.as.customers(s)))),
       av.kpi("Con cuenta Google", Nat.show(av.accounts(S.as.customers(s))))]),
     W.el("table", [], [M.cm.head(["Cliente", "Email", "Teléfono", "Pedidos", "Total cobrado", "Último pedido", "", ""]),
       W.el("tbody", [], av.cust.body(S.as.customers(s)))])],
    av.history(s, S.as.cust(s)))

# Mensajes
# --------

def av.unread(ms: List<&2, T.ty.Message>) -> Nat:
  match ms:
    case Nil{}:
      0n
    case Con{T.ty.Message{i, n, e, p, m, c, r}, rest}:
      av.tally.at(Maybe.is_none(&2, String, r), av.unread(rest))

def av.msg.badge(unread: Bool) -> W.Html:
  match unread:
    case True{}:
      M.cm.el("span", "badge pending_payment", [av.t("Nuevo")])
    case False{}:
      M.cm.el("span", "badge completed", [av.t("Leído")])

def av.msg.btn(unread: Bool, +i: Nat) -> List<&2, W.Html>:
  match unread:
    case True{}:
      [M.cm.btn("pill", "read:" ++ Nat.show(i), [av.t("Marcar leído")])]
    case False{}:
      []

def av.msg.row(x: T.ty.Message) -> W.Html:
  match x:
    case T.ty.Message{+i, n, e, p, m, +c, +r}:
      W.el("tr", [],
        [av.td0(M.cm.time(c)), W.el("td", [], [W.el("strong", [], [av.t(n)])]),
         W.el("td", [], [av.t(e), W.el("br", [], []), M.cm.el("span", "mono", [av.t(p)])]),
         av.td0(m),
         W.el("td", [], [av.msg.badge(Maybe.is_none(&2, String, r))]),
         W.el("td", [], av.msg.btn(Maybe.is_none(&2, String, r), i))])

def av.msg.rows(ms: List<&2, T.ty.Message>) -> List<&2, W.Html>:
  match ms:
    case Nil{}:
      []
    case Con{x, rest}:
      av.msg.row(x) <> av.msg.rows(rest)

def av.msg.body(ms: List<&2, T.ty.Message>) -> List<&2, W.Html>:
  match ms:
    case Nil{}:
      [M.cm.empty.row("6", "Sin mensajes todavía.")]
    case Con{x, rest}:
      av.msg.rows(Con{x, rest})

def av.mensajes(+s: S.as.S) -> List<&2, W.Html>:
  [M.cm.el("div", "kpis", [av.kpi("Mensajes", Nat.show(List.length(&2, T.ty.Message, S.as.messages(s)))), av.kpi("Sin leer", Nat.show(av.unread(S.as.messages(s))))]),
   av.h2("Mensajes del formulario de contacto"),
   W.el("table", [], [M.cm.head(["Fecha", "Nombre", "Contacto", "Mensaje", "Estado", ""]), W.el("tbody", [], av.msg.body(S.as.messages(s)))])]

# The page
# --------

def av.tab(+s: S.as.S, n: Nat) -> List<&2, W.Html>:
  match n:
    case 0n:
      av.dashboard(s)
    case 1n:
      av.pedidos(s)
    case 2n:
      av.productos(s)
    case 3n:
      av.clientes(s)
    case x:
      av.mensajes(s)

def av.bar() -> W.Html:
  M.cm.el("header", "topbar",
    [M.cm.el("div", "brand", [av.t("Directo · Admin"), W.el("small", [], [av.t("Pedidos, productos, clientes y mensajes")])]),
     M.cm.el("div", "spacer", []),
     M.cm.btn("navbtn", "tab:0", [av.t("Dashboard")]), M.cm.btn("navbtn", "tab:1", [av.t("Pedidos")]),
     M.cm.btn("navbtn", "tab:2", [av.t("Productos")]), M.cm.btn("navbtn", "tab:3", [av.t("Clientes")]),
     M.cm.btn("navbtn", "tab:4", [av.t("Mensajes")]), M.cm.btn("navbtn", "logout", [av.t("Salir")])])

def av.login(+s: S.as.S) -> List<&2, W.Html>:
  [M.cm.el("div", "wrap", [M.cm.el("div", "panel",
     [av.h2("Administración — Directo"),
      M.cm.field("Contraseña", [W.Prop{"type", "password"}], S.as.pw(s), "pw"),
      M.cm.btn("cta", "login", [av.t("Entrar")]),
      M.cm.el("p", "error", [av.t(S.as.loginErr(s))])])])]

def av.screen(+s: S.as.S, n: Nat) -> List<&2, W.Html>:
  match n:
    case 0n:
      [M.cm.el("p", "muted", [av.t("Cargando…")])]
    case 1n:
      av.login(s)
    case x:
      [av.bar(), M.cm.el("div", "wrap", av.tab(s, S.as.tab(s)))]

def av.view(+s: S.as.S) -> W.Html:
  W.el("div", [], av.screen(s, S.as.screen(s)))
