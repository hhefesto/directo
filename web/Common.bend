import Base
import ../shared/Types.bend as T
import ../../bend-json/Json.bend as J
import ../../bend-json/Codec.bend as C
import ../../bend-text/Text.bend as X
import ../../bend-frp/Web.bend as W

# Common: what the storefront and the admin share (frontend/common/
# Common.hs): requests and what their answers read as, the request bodies'
# JSON, a few widgets and the formats of money and times.
#
# Every def is prefixed `cm.` (a program's defs share one namespace).

# A choice whose branches are computed only when taken
def cm.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

# Requests (Common.hs's XHR wrappers): the answer comes back as an input
# with the tag, or the tag and ":failed" for a status past 2xx
# ----------------------------------------------------------------------

def cm.get(+tag: String, +url: String) -> W.Effect:
  W.Http{tag, "GET", url, ""}

def cm.post(+tag: String, +url: String, +body: String) -> W.Effect:
  W.Http{tag, "POST", url, body}

def cm.put(+tag: String, +url: String, +body: String) -> W.Effect:
  W.Http{tag, "PUT", url, body}

def cm.del(+tag: String, +url: String) -> W.Effect:
  W.Http{tag, "DELETE", url, ""}

# a function of the page's (page.html: the hash, a redirect, print, copy)
def cm.host(+tag: String, +name: String, +arg: String) -> W.Effect:
  W.Host{tag, name, arg}

# Answers read (decodeXhr, getAndDecode): what does not read is nothing
# ---------------------------------------------------------------------

def cm.justs(-A: Data, xs: List<&2, Maybe<&2, A>>) -> List<&2, A>:
  match xs:
    case Nil{}:
      []
    case Con{None{}, rest}:
      cm.justs(A, rest)
    case Con{Some{x}, rest}:
      x <> cm.justs(A, rest)

def cm.products.of(vs: List<&2, C.js.Val(T.ty.Product.sh())>) -> List<&2, Maybe<&2, T.ty.Product>>:
  match vs:
    case Nil{}:
      []
    case Con{v, rest}:
      T.ty.Product.of(v) <> cm.products.of(rest)

def cm.products.got(m: Maybe<&2, List<&2, C.js.Val(T.ty.Product.sh())>>) -> List<&2, T.ty.Product>:
  match m:
    case None{}:
      []
    case Some{vs}:
      cm.justs(T.ty.Product, cm.products.of(vs))

# a list of products, as /api/products and /api/admin/products answer it
def cm.products(+body: String) -> List<&2, T.ty.Product>:
  cm.products.got(C.js.decode(C.js.SList{T.ty.Product.sh()}, body))

def cm.user.got(m: Maybe<&2, C.js.Val(T.ty.User.sh())>) -> Maybe<&2, T.ty.User>:
  match m:
    case None{}:
      None{}
    case Some{v}:
      Some{T.ty.User.of(v)}

def cm.user(+body: String) -> Maybe<&2, T.ty.User>:
  cm.user.got(C.js.decode(T.ty.User.sh(), body))

def cm.names.got(m: Maybe<&2, C.js.P<List<&2, String>, Unit>>) -> List<&2, String>:
  match m:
    case None{}:
      []
    case Some{C.js.P{ns, u}}:
      ns

# the providers /api/auth/config and /api/payment-config name
def cm.auths(+body: String) -> List<&2, String>:
  cm.names.got(C.js.decode(T.ty.AuthCfg.sh(), body))

def cm.pays(+body: String) -> List<&2, String>:
  cm.names.got(C.js.decode(T.ty.PayCfg.sh(), body))

def cm.placed.got(m: Maybe<&2, C.js.Val(T.ty.Placed.sh())>) -> Maybe<&2, T.ty.Placed>:
  match m:
    case None{}:
      None{}
    case Some{v}:
      Some{T.ty.Placed.of(v)}

def cm.placed(+body: String) -> Maybe<&2, T.ty.Placed>:
  cm.placed.got(C.js.decode(T.ty.Placed.sh(), body))

def cm.summaries.of(vs: List<&2, C.js.Val(T.ty.Summary.sh())>) -> List<&2, Maybe<&2, T.ty.Summary>>:
  match vs:
    case Nil{}:
      []
    case Con{v, rest}:
      T.ty.Summary.of(v) <> cm.summaries.of(rest)

def cm.summaries.got(m: Maybe<&2, List<&2, C.js.Val(T.ty.Summary.sh())>>) -> List<&2, T.ty.Summary>:
  match m:
    case None{}:
      []
    case Some{vs}:
      cm.justs(T.ty.Summary, cm.summaries.of(vs))

def cm.summaries(+body: String) -> List<&2, T.ty.Summary>:
  cm.summaries.got(C.js.decode(C.js.SList{T.ty.Summary.sh()}, body))

def cm.status.got(m: Maybe<&2, String>) -> Maybe<&2, T.ty.St>:
  match m:
    case None{}:
      None{}
    case Some{+t}:
      T.ty.st.of.json(t)

# an order's state, as /api/orders/REF/status answers it
def cm.status(+body: String) -> Maybe<&2, T.ty.St>:
  cm.status.got(C.js.decode(C.js.SText{}, body))

# Bodies (what aeson's generic ToJSON writes; the backend reads any order)
# -----------------------------------------------------------------------

def cm.mstr(m: Maybe<&2, String>) -> J.js.Json:
  match m:
    case None{}:
      J.js.Null{}
    case Some{s}:
      J.js.Str{s}

def cm.mnat(m: Maybe<&2, Nat>) -> J.js.Json:
  match m:
    case None{}:
      J.js.Null{}
    case Some{n}:
      J.js.nat(n)

def cm.obj(ks: List<&2, String>, vs: List<&2, J.js.Json>) -> String:
  J.js.show(J.js.Obj{ks, vs})

# LoginRequest, ShipReq: one text each
def cm.login.json(+pw: String) -> String:
  cm.obj(["lrPassword"], [J.js.Str{pw}])

def cm.ship.json(+w: String) -> String:
  cm.obj(["srWaybill"], [J.js.Str{w}])

def cm.contact.json(c: T.ty.Contact) -> String:
  match c:
    case T.ty.Contact{n, e, p, m}:
      cm.obj(["crEmail", "crMessage", "crName", "crPhone"], [J.js.Str{e}, J.js.Str{m}, J.js.Str{n}, J.js.Str{p}])

def cm.addr.json(a: T.ty.Addr) -> J.js.Json:
  match a:
    case T.ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}:
      J.js.Obj{["calle", "ciudad", "codigoPostal", "colonia", "estado", "numero", "referencias"],
        [J.js.Str{calle}, J.js.Str{ciudad}, J.js.Str{cp}, J.js.Str{colonia}, J.js.Str{estado}, J.js.Str{numero}, cm.mstr(refs)]}

# Cart lines: their ids and quantities
type cm.Item is Data:
  cm.Item{pid: Nat, q: Nat}

def cm.items.json(xs: List<&2, cm.Item>) -> List<&2, J.js.Json>:
  match xs:
    case Nil{}:
      []
    case Con{cm.Item{p, q}, rest}:
      J.js.Obj{["ciProductId", "ciQuantity"], [J.js.nat(p), J.js.nat(q)]} <> cm.items.json(rest)

# CheckoutReq: who, where to, what, and the provider chosen (null: the
# backend's first)
def cm.checkout.json(+name: String, +email: String, +phone: String, a: T.ty.Addr, xs: List<&2, cm.Item>, pr: Maybe<&2, String>) -> String:
  cm.obj(["address", "customerEmail", "customerName", "customerPhone", "items", "paymentProvider"],
    [cm.addr.json(a), J.js.Str{email}, J.js.Str{name}, J.js.Str{phone}, J.js.Arr{cm.items.json(xs)}, cm.mstr(pr)])

# ProductInput, its numbers as typed (whole numbers)
def cm.pinput.json(+sku: String, +slug: String, +name: String, c: T.ty.Cat, +brand: String, +price: Nat, +stock: Nat,
    weight: Maybe<&2, Nat>, image: Maybe<&2, String>, active: Bool) -> String:
  cm.obj(["piActive", "piBrand", "piCategory", "piImageUrl", "piName", "piPriceCents", "piSku", "piSlug", "piStock", "piWeightGrams"],
    [J.js.Bool{active}, J.js.Str{brand}, J.js.Str{T.ty.cat.name(c)}, cm.mstr(image), J.js.Str{name}, J.js.nat(price),
     J.js.Str{sku}, J.js.Str{slug}, J.js.nat(stock), cm.mnat(weight)])

# Text
# ----

# a letter in lower case (ASCII, and Latin-1's capitals: Á is á, Ñ is ñ)
def cm.lower.c(+c: U32) -> U32:
  cm.if(U32, (U32.is_ge(c, 65) && U32.is_le(c, 90)) || (U32.is_ge(c, 192) && U32.is_le(c, 222) && Bool.not(U32.is_eq(c, 215))),
    u => (c + 32 : U32), u => c)

# T.toLower, for the text a catalog holds
def cm.lower(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      SCon{Chr{cm.lower.c(c)}, cm.lower(t)}

# whether needle is somewhere in s (T.isInfixOf)
def cm.infix(+needle: String, s: String) -> Bool:
  match s:
    case SNil{}:
      String.is_empty(needle)
    case SCon{+h, +t}:
      String.starts_with(SCon{h, t}, needle) || cm.infix(needle, t)

def cm.digits(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, +t}:
      cm.if(String, U32.is_ge(c, 48) && U32.is_le(c, 57), u => SCon{Chr{c}, cm.digits(t)}, u => cm.digits(t))

# whether the text, stripped, is not empty (nonEmpty)
def cm.filled(s: String) -> Bool:
  Maybe.is_some(&2, String, T.ty.nonempty(s))

# a UTCTime's text (aeson's: 2026-07-09T18:04:05.123Z) as fmtDay and fmtTime
# write it: "2026-07-09", "2026-07-09 18:04"
def cm.day(s: String) -> String:
  String.take(s, 10n)

def cm.time(+s: String) -> String:
  String.take(s, 10n) ++ " " ++ String.take(String.drop(s, 11n), 5n)

# Widgets
# -------

def cm.t(s: String) -> W.Html:
  W.text(s)

def cm.el(+tag: String, +c: String, kids: List<&2, W.Html>) -> W.Html:
  W.el(tag, [W.cls(c)], kids)

def cm.btn(+c: String, +tag: String, kids: List<&2, W.Html>) -> W.Html:
  W.el("button", [W.cls(c), W.On{"click", tag}], kids)

# a button with no class (Reflex's elAttr' "button" mempty)
def cm.button(+tag: String, kids: List<&2, W.Html>) -> W.Html:
  W.el("button", [W.On{"click", tag}], kids)

def cm.disabled(b: Bool) -> List<&2, W.Attr>:
  match b:
    case True{}:
      [W.Prop{"disabled", "disabled"}]
    case False{}:
      []

# a labelled input (field): its label, the input's attributes, its value,
# and the tag its input event goes by
def cm.field(+label: String, attrs: List<&2, W.Attr>, +value: String, +tag: String) -> W.Html:
  cm.el("div", "field", [W.el("label", [], [cm.t(label)]),
    W.el("input", List.append(&2, W.Attr, attrs, [W.Prop{"value", value}, W.On{"input", tag}]), [])])

# an order's state as a badge (statusBadge)
def cm.badge(+s: T.ty.St) -> W.Html:
  W.el("span", [W.cls("badge " ++ T.ty.st.db(s))], [cm.t(T.ty.st.label(s))])

# a table's head (each a th)
def cm.ths(hs: List<&2, String>) -> List<&2, W.Html>:
  match hs:
    case Nil{}:
      []
    case Con{h, rest}:
      W.el("th", [], [cm.t(h)]) <> cm.ths(rest)

def cm.head(hs: List<&2, String>) -> W.Html:
  W.el("thead", [], [W.el("tr", [], cm.ths(hs))])

# a row that says the table is empty
def cm.empty.row(+n: String, +msg: String) -> W.Html:
  W.el("tr", [], [W.el("td", [W.Prop{"colspan", n}], [cm.el("span", "muted", [cm.t(msg)])])])

# money (mxn): "$1,234.50 MXN"
def cm.mxn(+cents: Nat) -> String:
  T.ty.mxn(cents)

# centsToMxn: "$1,234.50"
def cm.mxn.text(+cents: Nat) -> String:
  T.ty.mxn.text(cents)

# The admin's answers
# -------------------

def cm.detail.got(m: Maybe<&2, C.js.Val(T.ty.Detail.sh())>) -> Maybe<&2, T.ty.Detail>:
  match m:
    case None{}:
      None{}
    case Some{v}:
      T.ty.Detail.of(v)

# an order's detail (/api/admin/orders/ID)
def cm.detail(+body: String) -> Maybe<&2, T.ty.Detail>:
  cm.detail.got(C.js.decode(T.ty.Detail.sh(), body))

def cm.guia.got(m: Maybe<&2, C.js.Val(T.ty.Guia.sh())>) -> Maybe<&2, T.ty.Guia>:
  match m:
    case None{}:
      None{}
    case Some{v}:
      Some{T.ty.Guia.of(v)}

# its guía DHL (/api/admin/orders/ID/guia)
def cm.guia(+body: String) -> Maybe<&2, T.ty.Guia>:
  cm.guia.got(C.js.decode(T.ty.Guia.sh(), body))

def cm.customers.of(vs: List<&2, C.js.Val(T.ty.Customer.sh())>) -> List<&2, T.ty.Customer>:
  match vs:
    case Nil{}:
      []
    case Con{v, rest}:
      T.ty.Customer.of(v) <> cm.customers.of(rest)

def cm.customers.got(m: Maybe<&2, List<&2, C.js.Val(T.ty.Customer.sh())>>) -> List<&2, T.ty.Customer>:
  match m:
    case None{}:
      []
    case Some{vs}:
      cm.customers.of(vs)

def cm.customers(+body: String) -> List<&2, T.ty.Customer>:
  cm.customers.got(C.js.decode(C.js.SList{T.ty.Customer.sh()}, body))

def cm.messages.of(vs: List<&2, C.js.Val(T.ty.Message.sh())>) -> List<&2, T.ty.Message>:
  match vs:
    case Nil{}:
      []
    case Con{v, rest}:
      T.ty.Message.of(v) <> cm.messages.of(rest)

def cm.messages.got(m: Maybe<&2, List<&2, C.js.Val(T.ty.Message.sh())>>) -> List<&2, T.ty.Message>:
  match m:
    case None{}:
      []
    case Some{vs}:
      cm.messages.of(vs)

def cm.messages(+body: String) -> List<&2, T.ty.Message>:
  cm.messages.got(C.js.decode(C.js.SList{T.ty.Message.sh()}, body))
