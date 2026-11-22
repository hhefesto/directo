import Base
import ../../bend-text/Text.bend as X
import ../../bend-json/Json.bend as J
import ../../bend-json/Codec.bend as C

# Types: what the backend and the pages say to each other (shared/src/
# Directo/Types.hs), as Bend data, with their JSON as aeson's generic
# instances write it: a record is an object, its fields by name (aeson's
# KeyMap writes them in that order), Maybe as null or the value (a missing
# field reads as None), a nullary constructor as its name.
#
# Each record has a shape (bend-json's Codec: `C.js.Val(shape)` is the type
# it describes, fields in the order of their names) and two conversions,
# to the shape's value and back, so `ty.X.json(x)` is x's JSON and
# `ty.X.read(text)` x read back.
#
# Every def is prefixed `ty.` (a program's defs share one namespace).

# A choice whose branches are computed only when taken (Bool.pick computes
# both)
def ty.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

# Categories
# ----------

# The nine catalog categories of the Querétaro store.
type ty.Cat is Data:
  ty.Lavadoras{}
  ty.Secadoras{}
  ty.Refrigeradores{}
  ty.Licuadoras{}
  ty.Cocina{}
  ty.AiresAcondicionados{}
  ty.Extractores{}
  ty.MotoresYBombas{}
  ty.Otros{}

def ty.cats() -> List<&2, ty.Cat>:
  [ty.Lavadoras{}, ty.Secadoras{}, ty.Refrigeradores{}, ty.Licuadoras{}, ty.Cocina{},
   ty.AiresAcondicionados{}, ty.Extractores{}, ty.MotoresYBombas{}, ty.Otros{}]

# its constructor's name (Haskell's show): what the database stores and
# what its JSON is
def ty.cat.name(c: ty.Cat) -> String:
  match c:
    case ty.Lavadoras{}:
      "Lavadoras"
    case ty.Secadoras{}:
      "Secadoras"
    case ty.Refrigeradores{}:
      "Refrigeradores"
    case ty.Licuadoras{}:
      "Licuadoras"
    case ty.Cocina{}:
      "Cocina"
    case ty.AiresAcondicionados{}:
      "AiresAcondicionados"
    case ty.Extractores{}:
      "Extractores"
    case ty.MotoresYBombas{}:
      "MotoresYBombas"
    case ty.Otros{}:
      "Otros"

# what the pages show (categoryLabel)
def ty.cat.label(c: ty.Cat) -> String:
  match c:
    case ty.AiresAcondicionados{}:
      "Aires Acondicionados"
    case ty.MotoresYBombas{}:
      "Motores y Bombas"
    case x:
      ty.cat.name(x)

def ty.cat.eq(a: ty.Cat, b: ty.Cat) -> Bool:
  String.eq(ty.cat.name(a), ty.cat.name(b))

def ty.cat.hit(+t: String, +c: ty.Cat) -> Bool:
  String.eq(t, ty.cat.label(c)) || String.eq(t, ty.cat.name(c))

def ty.cat.find(cs: List<&2, ty.Cat>, +t: String) -> Maybe<&2, ty.Cat>:
  match cs:
    case Nil{}:
      None{}
    case Con{+c, rest}:
      ty.if(Maybe<&2, ty.Cat>, ty.cat.hit(t, c), u => Some{c}, u => ty.cat.find(rest, t))

# categoryFromText: a label or a constructor's name
def ty.cat.read(+t: String) -> Maybe<&2, ty.Cat>:
  ty.cat.find(ty.cats(), t)

def ty.cat.byname(cs: List<&2, ty.Cat>, +t: String) -> Maybe<&2, ty.Cat>:
  match cs:
    case Nil{}:
      None{}
    case Con{+c, rest}:
      ty.if(Maybe<&2, ty.Cat>, String.eq(t, ty.cat.name(c)), u => Some{c}, u => ty.cat.byname(rest, t))

# its JSON's text read back (aeson reads a nullary constructor by its name
# only)
def ty.cat.of.json(+t: String) -> Maybe<&2, ty.Cat>:
  ty.cat.byname(ty.cats(), t)

# a stored category (Db.hs's FromField: what does not read is Otros)
def ty.cat.of.db(+t: String) -> ty.Cat:
  Maybe.default(&2, ty.Cat, ty.cat.read(t), ty.Otros{})

# Orders' states
# --------------

type ty.St is Data:
  ty.Created{}
  ty.PendingPayment{}
  ty.Paid{}
  ty.Shipped{}
  ty.Completed{}
  ty.Cancelled{}

def ty.sts() -> List<&2, ty.St>:
  [ty.Created{}, ty.PendingPayment{}, ty.Paid{}, ty.Shipped{}, ty.Completed{}, ty.Cancelled{}]

# its constructor's name: its JSON
def ty.st.name(s: ty.St) -> String:
  match s:
    case ty.Created{}:
      "Created"
    case ty.PendingPayment{}:
      "PendingPayment"
    case ty.Paid{}:
      "Paid"
    case ty.Shipped{}:
      "Shipped"
    case ty.Completed{}:
      "Completed"
    case ty.Cancelled{}:
      "Cancelled"

# what the pages show (orderStatusLabel)
def ty.st.label(s: ty.St) -> String:
  match s:
    case ty.Created{}:
      "Creado"
    case ty.PendingPayment{}:
      "Pago pendiente"
    case ty.Paid{}:
      "Pagado"
    case ty.Shipped{}:
      "Enviado"
    case ty.Completed{}:
      "Completado"
    case ty.Cancelled{}:
      "Cancelado"

# what the database stores (orderStatusToText)
def ty.st.db(s: ty.St) -> String:
  match s:
    case ty.Created{}:
      "created"
    case ty.PendingPayment{}:
      "pending_payment"
    case ty.Paid{}:
      "paid"
    case ty.Shipped{}:
      "shipped"
    case ty.Completed{}:
      "completed"
    case ty.Cancelled{}:
      "cancelled"

def ty.st.eq(a: ty.St, b: ty.St) -> Bool:
  String.eq(ty.st.db(a), ty.st.db(b))

def ty.st.find(ss: List<&2, ty.St>, +t: String) -> Maybe<&2, ty.St>:
  match ss:
    case Nil{}:
      None{}
    case Con{+s, rest}:
      ty.if(Maybe<&2, ty.St>, String.eq(t, ty.st.db(s)), u => Some{s}, u => ty.st.find(rest, t))

# orderStatusFromText: the database's text
def ty.st.read(+t: String) -> Maybe<&2, ty.St>:
  ty.st.find(ty.sts(), t)

def ty.st.byname(ss: List<&2, ty.St>, +t: String) -> Maybe<&2, ty.St>:
  match ss:
    case Nil{}:
      None{}
    case Con{+s, rest}:
      ty.if(Maybe<&2, ty.St>, String.eq(t, ty.st.name(s)), u => Some{s}, u => ty.st.byname(rest, t))

def ty.st.of.json(+t: String) -> Maybe<&2, ty.St>:
  ty.st.byname(ty.sts(), t)

# a stored state (Db.hs's FromField: what does not read is Created)
def ty.st.of.db(+t: String) -> ty.St:
  Maybe.default(&2, ty.St, ty.st.read(t), ty.Created{})

# The store
# ---------

# The physical store in Querétaro: the one place its identity lives.
def ty.store.name() -> String:
  "Directo — Refacciones para Electrodomésticos"

def ty.store.address() -> List<&2, String>:
  ["Zaragoza Pte. 45, Centro", "Querétaro, Qro. 76000"]

def ty.store.phone() -> String:
  "442 215 4990"

def ty.store.email() -> String:
  "crelsadecv@aol.com"

def ty.store.map() -> String:
  "https://www.google.com/maps?q=20.586015,-100.397845"

type ty.Hours is Data:
  ty.Hours{days: String, hours: String}

def ty.store.hours() -> List<&2, ty.Hours>:
  [ty.Hours{"Lun – Vie", "09:00 – 19:00"}, ty.Hours{"Sábado", "09:00 – 14:00"}, ty.Hours{"Domingo", "Cerrado"}]

# Money and text
# --------------

def ty.group.at(three: Bool, c: Char, +n: Nat, more: Nat -> String) -> String:
  match three:
    case True{}:
      SCon{Chr{44}, SCon{c, more(1n)}}
    case False{}:
      SCon{c, more(Nat.add(n, 1n))}

# digits, least significant first, a comma after every three (but the last)
def ty.group(cs: String, +n: Nat) -> String:
  match cs:
    case SNil{}:
      ""
    case SCon{c, rest}:
      ty.group.at(Nat.is_eq(n, 3n), c, n, k => ty.group(rest, k))

def ty.pad2(s: String) -> String:
  match s:
    case SCon{c, SNil{}}:
      SCon{Chr{48}, SCon{c, SNil{}}}
    case t:
      t

def ty.mxn.split(qr: Nat & Nat) -> String:
  match qr:
    case (q, r):
      "$" ++ String.reverse(ty.group(String.reverse(Nat.show(q)), 0n)) ++ "." ++ ty.pad2(Nat.show(r))

# centavos as "$1,234.50" (centsToMxn)
def ty.mxn.text(+cents: Nat) -> String:
  ty.mxn.split(Nat.divmod(cents, 100n))

# centavos as "$1,234.50 MXN" (the pages' mxn)
def ty.mxn(+cents: Nat) -> String:
  ty.mxn.text(cents) ++ " MXN"

def ty.nonempty.at(empty: Bool, s: String) -> Maybe<&2, String>:
  match empty:
    case True{}:
      None{}
    case False{}:
      Some{s}

def ty.nonempty.strip(+s: String) -> Maybe<&2, String>:
  ty.nonempty.at(String.is_empty(s), s)

# trimmed text, or None when blank (nonEmpty)
def ty.nonempty(s: String) -> Maybe<&2, String>:
  ty.nonempty.strip(X.tx.strip(s))

# Shapes
# ------

def ty.f(+k: String, +t: C.js.Sh, +r: C.js.Sh) -> C.js.Sh:
  C.js.SField{k, t, r}

def ty.end() -> C.js.Sh:
  C.js.SEnd{}

def ty.nat() -> C.js.Sh:
  C.js.SNat{}

def ty.text() -> C.js.Sh:
  C.js.SText{}

def ty.bool() -> C.js.Sh:
  C.js.SBool{}

def ty.list(+t: C.js.Sh) -> C.js.Sh:
  C.js.SList{t}

def ty.opt(+t: C.js.Sh) -> C.js.Sh:
  C.js.SMaybe{t}

# The records
# -----------
#
# Each as Types.hs declares it (the fields in its order); its shape names
# the fields by their JSON names, in the order aeson writes them.

type ty.Product is Data:
  ty.Product{id: Nat, sku: String, slug: String, name: String, cat: ty.Cat, brand: String, price: Nat, stock: Nat, weight: Maybe<&2, Nat>, image: Maybe<&2, String>, active: Bool}

def ty.Product.sh() -> C.js.Sh:
  ty.f("active", ty.bool(), ty.f("brand", ty.text(), ty.f("category", ty.text(), ty.f("imageUrl", ty.opt(ty.text()),
    ty.f("name", ty.text(), ty.f("priceCents", ty.nat(), ty.f("productId", ty.nat(), ty.f("sku", ty.text(),
    ty.f("slug", ty.text(), ty.f("stock", ty.nat(), ty.f("weightGrams", ty.opt(ty.nat()), ty.end())))))))))))

def ty.Product.to(p: ty.Product) -> C.js.Val(ty.Product.sh()):
  match p:
    case ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      C.js.P{active, C.js.P{brand, C.js.P{ty.cat.name(cat), C.js.P{image, C.js.P{name, C.js.P{price, C.js.P{id,
        C.js.P{sku, C.js.P{slug, C.js.P{stock, C.js.P{weight, Unit{}}}}}}}}}}}}

def ty.Product.mk(id: Nat, sku: String, slug: String, name: String, brand: String, price: Nat, stock: Nat, weight: Maybe<&2, Nat>, image: Maybe<&2, String>, active: Bool, c: Maybe<&2, ty.Cat>) -> Maybe<&2, ty.Product>:
  match c:
    case None{}:
      None{}
    case Some{cat}:
      Some{ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}}

def ty.Product.of(v: C.js.Val(ty.Product.sh())) -> Maybe<&2, ty.Product>:
  match v:
    case C.js.P{active, C.js.P{brand, C.js.P{+cat, C.js.P{image, C.js.P{name, C.js.P{price, C.js.P{id,
      C.js.P{sku, C.js.P{slug, C.js.P{stock, C.js.P{weight, u}}}}}}}}}}}:
      ty.Product.mk(id, sku, slug, name, brand, price, stock, weight, image, active, ty.cat.of.json(cat))

# Admin create/update payload (the product's id is taken from the URL)
type ty.PInput is Data:
  ty.PInput{sku: String, slug: String, name: String, cat: ty.Cat, brand: String, price: Nat, stock: Nat, weight: Maybe<&2, Nat>, image: Maybe<&2, String>, active: Bool}

def ty.PInput.sh() -> C.js.Sh:
  ty.f("piActive", ty.bool(), ty.f("piBrand", ty.text(), ty.f("piCategory", ty.text(), ty.f("piImageUrl", ty.opt(ty.text()),
    ty.f("piName", ty.text(), ty.f("piPriceCents", ty.nat(), ty.f("piSku", ty.text(), ty.f("piSlug", ty.text(),
    ty.f("piStock", ty.nat(), ty.f("piWeightGrams", ty.opt(ty.nat()), ty.end()))))))))))

def ty.PInput.to(p: ty.PInput) -> C.js.Val(ty.PInput.sh()):
  match p:
    case ty.PInput{sku, slug, name, cat, brand, price, stock, weight, image, active}:
      C.js.P{active, C.js.P{brand, C.js.P{ty.cat.name(cat), C.js.P{image, C.js.P{name, C.js.P{price,
        C.js.P{sku, C.js.P{slug, C.js.P{stock, C.js.P{weight, Unit{}}}}}}}}}}}

def ty.PInput.mk(sku: String, slug: String, name: String, brand: String, price: Nat, stock: Nat, weight: Maybe<&2, Nat>, image: Maybe<&2, String>, active: Bool, c: Maybe<&2, ty.Cat>) -> Maybe<&2, ty.PInput>:
  match c:
    case None{}:
      None{}
    case Some{cat}:
      Some{ty.PInput{sku, slug, name, cat, brand, price, stock, weight, image, active}}

def ty.PInput.of(v: C.js.Val(ty.PInput.sh())) -> Maybe<&2, ty.PInput>:
  match v:
    case C.js.P{active, C.js.P{brand, C.js.P{+cat, C.js.P{image, C.js.P{name, C.js.P{price,
      C.js.P{sku, C.js.P{slug, C.js.P{stock, C.js.P{weight, u}}}}}}}}}}:
      ty.PInput.mk(sku, slug, name, brand, price, stock, weight, image, active, ty.cat.of.json(cat))

type ty.Item is Data:
  ty.Item{pid: Nat, qty: Nat}

def ty.Item.sh() -> C.js.Sh:
  ty.f("ciProductId", ty.nat(), ty.f("ciQuantity", ty.nat(), ty.end()))

def ty.Item.to(i: ty.Item) -> C.js.Val(ty.Item.sh()):
  match i:
    case ty.Item{p, q}:
      C.js.P{p, C.js.P{q, Unit{}}}

def ty.Item.of(v: C.js.Val(ty.Item.sh())) -> ty.Item:
  match v:
    case C.js.P{p, C.js.P{q, u}}:
      ty.Item{p, q}

type ty.Addr is Data:
  ty.Addr{calle: String, numero: String, colonia: String, cp: String, ciudad: String, estado: String, refs: Maybe<&2, String>}

def ty.Addr.sh() -> C.js.Sh:
  ty.f("calle", ty.text(), ty.f("ciudad", ty.text(), ty.f("codigoPostal", ty.text(), ty.f("colonia", ty.text(),
    ty.f("estado", ty.text(), ty.f("numero", ty.text(), ty.f("referencias", ty.opt(ty.text()), ty.end())))))))

def ty.Addr.to(a: ty.Addr) -> C.js.Val(ty.Addr.sh()):
  match a:
    case ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}:
      C.js.P{calle, C.js.P{ciudad, C.js.P{cp, C.js.P{colonia, C.js.P{estado, C.js.P{numero, C.js.P{refs, Unit{}}}}}}}}

def ty.Addr.of(v: C.js.Val(ty.Addr.sh())) -> ty.Addr:
  match v:
    case C.js.P{calle, C.js.P{ciudad, C.js.P{cp, C.js.P{colonia, C.js.P{estado, C.js.P{numero, C.js.P{refs, u}}}}}}}:
      ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}

type ty.Checkout is Data:
  ty.Checkout{name: String, email: String, phone: String, addr: ty.Addr, items: List<&2, ty.Item>, provider: Maybe<&2, String>}

def ty.Checkout.sh() -> C.js.Sh:
  ty.f("address", ty.Addr.sh(), ty.f("customerEmail", ty.text(), ty.f("customerName", ty.text(), ty.f("customerPhone", ty.text(),
    ty.f("items", ty.list(ty.Item.sh()), ty.f("paymentProvider", ty.opt(ty.text()), ty.end()))))))

def ty.items.to(xs: List<&2, ty.Item>) -> List<&2, C.js.Val(ty.Item.sh())>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      ty.Item.to(x) <> ty.items.to(rest)

def ty.items.of(xs: List<&2, C.js.Val(ty.Item.sh())>) -> List<&2, ty.Item>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      ty.Item.of(x) <> ty.items.of(rest)

def ty.Checkout.to(c: ty.Checkout) -> C.js.Val(ty.Checkout.sh()):
  match c:
    case ty.Checkout{name, email, phone, addr, items, provider}:
      C.js.P{ty.Addr.to(addr), C.js.P{email, C.js.P{name, C.js.P{phone, C.js.P{ty.items.to(items), C.js.P{provider, Unit{}}}}}}}

def ty.Checkout.of(v: C.js.Val(ty.Checkout.sh())) -> ty.Checkout:
  match v:
    case C.js.P{addr, C.js.P{email, C.js.P{name, C.js.P{phone, C.js.P{items, C.js.P{provider, u}}}}}}:
      ty.Checkout{name, email, phone, ty.Addr.of(addr), ty.items.of(items), provider}

type ty.Placed is Data:
  ty.Placed{ref: String, url: Maybe<&2, String>}

def ty.Placed.sh() -> C.js.Sh:
  ty.f("initPoint", ty.opt(ty.text()), ty.f("orderRef", ty.text(), ty.end()))

def ty.Placed.to(c: ty.Placed) -> C.js.Val(ty.Placed.sh()):
  match c:
    case ty.Placed{r, u}:
      C.js.P{u, C.js.P{r, Unit{}}}

def ty.Placed.of(v: C.js.Val(ty.Placed.sh())) -> ty.Placed:
  match v:
    case C.js.P{u, C.js.P{r, x}}:
      ty.Placed{r, u}

# An order in a list: its created time is aeson's text of a UTCTime
# ("2026-07-09T18:04:05.123456Z"), kept as that text.
type ty.Summary is Data:
  ty.Summary{id: Nat, ref: String, st: ty.St, customer: String, total: Nat, waybill: Maybe<&2, String>, created: String}

def ty.Summary.sh() -> C.js.Sh:
  ty.f("osCreatedAt", ty.text(), ty.f("osCustomer", ty.text(), ty.f("osId", ty.nat(), ty.f("osRef", ty.text(),
    ty.f("osStatus", ty.text(), ty.f("osTotalCents", ty.nat(), ty.f("osWaybill", ty.opt(ty.text()), ty.end())))))))

def ty.Summary.to(s: ty.Summary) -> C.js.Val(ty.Summary.sh()):
  match s:
    case ty.Summary{id, ref, st, customer, total, waybill, created}:
      C.js.P{created, C.js.P{customer, C.js.P{id, C.js.P{ref, C.js.P{ty.st.name(st), C.js.P{total, C.js.P{waybill, Unit{}}}}}}}}

def ty.Summary.mk(id: Nat, ref: String, customer: String, total: Nat, waybill: Maybe<&2, String>, created: String, s: Maybe<&2, ty.St>) -> Maybe<&2, ty.Summary>:
  match s:
    case None{}:
      None{}
    case Some{st}:
      Some{ty.Summary{id, ref, st, customer, total, waybill, created}}

def ty.Summary.of(v: C.js.Val(ty.Summary.sh())) -> Maybe<&2, ty.Summary>:
  match v:
    case C.js.P{created, C.js.P{customer, C.js.P{id, C.js.P{ref, C.js.P{+st, C.js.P{total, C.js.P{waybill, u}}}}}}}:
      ty.Summary.mk(id, ref, customer, total, waybill, created, ty.st.of.json(st))

type ty.Line is Data:
  ty.Line{name: String, sku: String, qty: Nat, unit: Nat, weight: Maybe<&2, Nat>}

def ty.Line.sh() -> C.js.Sh:
  ty.f("olProductName", ty.text(), ty.f("olProductSku", ty.text(), ty.f("olQuantity", ty.nat(),
    ty.f("olUnitPriceCents", ty.nat(), ty.f("olWeightGrams", ty.opt(ty.nat()), ty.end())))))

def ty.Line.to(l: ty.Line) -> C.js.Val(ty.Line.sh()):
  match l:
    case ty.Line{n, s, q, p, w}:
      C.js.P{n, C.js.P{s, C.js.P{q, C.js.P{p, C.js.P{w, Unit{}}}}}}

def ty.Line.of(v: C.js.Val(ty.Line.sh())) -> ty.Line:
  match v:
    case C.js.P{n, C.js.P{s, C.js.P{q, C.js.P{p, C.js.P{w, u}}}}}:
      ty.Line{n, s, q, p, w}

def ty.lines.to(xs: List<&2, ty.Line>) -> List<&2, C.js.Val(ty.Line.sh())>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      ty.Line.to(x) <> ty.lines.to(rest)

def ty.lines.of(xs: List<&2, C.js.Val(ty.Line.sh())>) -> List<&2, ty.Line>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      ty.Line.of(x) <> ty.lines.of(rest)

type ty.Detail is Data:
  ty.Detail{summary: ty.Summary, email: String, phone: String, addr: ty.Addr, lines: List<&2, ty.Line>, mpStatus: Maybe<&2, String>, mpPayment: Maybe<&2, String>}

def ty.Detail.sh() -> C.js.Sh:
  ty.f("odAddress", ty.Addr.sh(), ty.f("odEmail", ty.text(), ty.f("odLines", ty.list(ty.Line.sh()), ty.f("odMpPayment", ty.opt(ty.text()),
    ty.f("odMpStatus", ty.opt(ty.text()), ty.f("odPhone", ty.text(), ty.f("odSummary", ty.Summary.sh(), ty.end())))))))

def ty.Detail.to(d: ty.Detail) -> C.js.Val(ty.Detail.sh()):
  match d:
    case ty.Detail{s, e, p, a, ls, ms, mp}:
      C.js.P{ty.Addr.to(a), C.js.P{e, C.js.P{ty.lines.to(ls), C.js.P{mp, C.js.P{ms, C.js.P{p, C.js.P{ty.Summary.to(s), Unit{}}}}}}}}

def ty.Detail.mk(e: String, p: String, a: ty.Addr, ls: List<&2, ty.Line>, ms: Maybe<&2, String>, mp: Maybe<&2, String>, m: Maybe<&2, ty.Summary>) -> Maybe<&2, ty.Detail>:
  match m:
    case None{}:
      None{}
    case Some{s}:
      Some{ty.Detail{s, e, p, a, ls, ms, mp}}

def ty.Detail.of(v: C.js.Val(ty.Detail.sh())) -> Maybe<&2, ty.Detail>:
  match v:
    case C.js.P{a, C.js.P{e, C.js.P{ls, C.js.P{mp, C.js.P{ms, C.js.P{p, C.js.P{s, u}}}}}}}:
      ty.Detail.mk(e, p, ty.Addr.of(a), ty.lines.of(ls), ms, mp, ty.Summary.of(s))

# Everything DHL asks for at the counter for one order (the sender is the
# store)
type ty.Guia is Data:
  ty.Guia{ref: String, name: String, phone: String, addr: ty.Addr, items: List<&2, ty.Line>, weight: Nat, value: Nat}

def ty.Guia.sh() -> C.js.Sh:
  ty.f("gDeclaredValueCents", ty.nat(), ty.f("gItems", ty.list(ty.Line.sh()), ty.f("gRecipientAddress", ty.Addr.sh(),
    ty.f("gRecipientName", ty.text(), ty.f("gRecipientPhone", ty.text(), ty.f("gReference", ty.text(),
    ty.f("gTotalWeightGrams", ty.nat(), ty.end())))))))

def ty.Guia.to(g: ty.Guia) -> C.js.Val(ty.Guia.sh()):
  match g:
    case ty.Guia{r, n, p, a, ls, w, v}:
      C.js.P{v, C.js.P{ty.lines.to(ls), C.js.P{ty.Addr.to(a), C.js.P{n, C.js.P{p, C.js.P{r, C.js.P{w, Unit{}}}}}}}}

def ty.Guia.of(x: C.js.Val(ty.Guia.sh())) -> ty.Guia:
  match x:
    case C.js.P{v, C.js.P{ls, C.js.P{a, C.js.P{n, C.js.P{p, C.js.P{r, C.js.P{w, u}}}}}}}:
      ty.Guia{r, n, p, ty.Addr.of(a), ty.lines.of(ls), w, v}

def ty.Login.sh() -> C.js.Sh:
  ty.f("lrPassword", ty.text(), ty.end())

def ty.Ship.sh() -> C.js.Sh:
  ty.f("srWaybill", ty.text(), ty.end())

# the signed-in customer, as the pages see them
type ty.User is Data:
  ty.User{name: String, email: String}

def ty.User.sh() -> C.js.Sh:
  ty.f("uiEmail", ty.text(), ty.f("uiName", ty.text(), ty.end()))

def ty.User.to(x: ty.User) -> C.js.Val(ty.User.sh()):
  match x:
    case ty.User{n, e}:
      C.js.P{e, C.js.P{n, Unit{}}}

def ty.User.of(x: C.js.Val(ty.User.sh())) -> ty.User:
  match x:
    case C.js.P{e, C.js.P{n, u}}:
      ty.User{n, e}

# which social-login providers the backend has credentials for
def ty.AuthCfg.sh() -> C.js.Sh:
  ty.f("acProviders", ty.list(ty.text()), ty.end())

# which payment providers it has credentials for
def ty.PayCfg.sh() -> C.js.Sh:
  ty.f("pcProviders", ty.list(ty.text()), ty.end())

# a submission of the public Contacto form
type ty.Contact is Data:
  ty.Contact{name: String, email: String, phone: String, message: String}

def ty.Contact.sh() -> C.js.Sh:
  ty.f("crEmail", ty.text(), ty.f("crMessage", ty.text(), ty.f("crName", ty.text(), ty.f("crPhone", ty.text(), ty.end()))))

def ty.Contact.to(x: ty.Contact) -> C.js.Val(ty.Contact.sh()):
  match x:
    case ty.Contact{n, e, p, m}:
      C.js.P{e, C.js.P{m, C.js.P{n, C.js.P{p, Unit{}}}}}

def ty.Contact.of(x: C.js.Val(ty.Contact.sh())) -> ty.Contact:
  match x:
    case C.js.P{e, C.js.P{m, C.js.P{n, C.js.P{p, u}}}}:
      ty.Contact{n, e, p, m}

# a stored contact message, as the admin's inbox lists it
type ty.Message is Data:
  ty.Message{id: Nat, name: String, email: String, phone: String, message: String, created: String, read: Maybe<&2, String>}

def ty.Message.sh() -> C.js.Sh:
  ty.f("cmCreatedAt", ty.text(), ty.f("cmEmail", ty.text(), ty.f("cmId", ty.nat(), ty.f("cmMessage", ty.text(),
    ty.f("cmName", ty.text(), ty.f("cmPhone", ty.text(), ty.f("cmReadAt", ty.opt(ty.text()), ty.end())))))))

def ty.Message.to(x: ty.Message) -> C.js.Val(ty.Message.sh()):
  match x:
    case ty.Message{i, n, e, p, m, c, r}:
      C.js.P{c, C.js.P{e, C.js.P{i, C.js.P{m, C.js.P{n, C.js.P{p, C.js.P{r, Unit{}}}}}}}}

def ty.Message.of(x: C.js.Val(ty.Message.sh())) -> ty.Message:
  match x:
    case C.js.P{c, C.js.P{e, C.js.P{i, C.js.P{m, C.js.P{n, C.js.P{p, C.js.P{r, u}}}}}}}:
      ty.Message{i, n, e, p, m, c, r}

# a customer aggregated from their orders (keyed by email)
type ty.Customer is Data:
  ty.Customer{email: String, name: String, phone: String, account: Bool, count: Nat, spent: Nat, last: String}

def ty.Customer.sh() -> C.js.Sh:
  ty.f("csEmail", ty.text(), ty.f("csHasAccount", ty.bool(), ty.f("csLastOrderAt", ty.text(), ty.f("csName", ty.text(),
    ty.f("csOrderCount", ty.nat(), ty.f("csPhone", ty.text(), ty.f("csTotalSpentCents", ty.nat(), ty.end())))))))

def ty.Customer.to(x: ty.Customer) -> C.js.Val(ty.Customer.sh()):
  match x:
    case ty.Customer{e, n, p, a, c, s, l}:
      C.js.P{e, C.js.P{a, C.js.P{l, C.js.P{n, C.js.P{c, C.js.P{p, C.js.P{s, Unit{}}}}}}}}

def ty.Customer.of(x: C.js.Val(ty.Customer.sh())) -> ty.Customer:
  match x:
    case C.js.P{e, C.js.P{a, C.js.P{l, C.js.P{n, C.js.P{c, C.js.P{p, C.js.P{s, u}}}}}}}:
      ty.Customer{e, n, p, a, c, s, l}
