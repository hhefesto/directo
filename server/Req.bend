import Base
import ./Aeson.bend as A
import ../shared/Types.bend as T
import ../shared/Int.bend as I
import ../../bend-json/Json.bend as J

# Req: the request bodies the backend reads, each as the Haskell backend
# reads it: its FromJSON instance in Directo.Types is GHC.Generics' with
# aeson's defaultOptions, so a record is an object whose fields are looked
# up in the order Types.hs declares them, the first that does not read
# saying why ("key ... not found", or what its value is not), a Maybe field
# may be missing or null, other keys are ignored, and a nullary sum
# (Category) is one of its constructors' names. The names in the messages
# are aeson's: "Directo.Types.Type(Constructor)".
#
# Every def is prefixed `rq.` (a program's defs share one namespace).

def rq.f(~X: Data, ~dec: J.js.Json -> Result<&2, &2, A.ae.Err, X>, +ks: List<&2, String>, +vs: List<&2, J.js.Json>, +ctx: String, +label: String) -> Result<&2, &2, A.ae.Err, X>:
  A.ae.field(~X, ~dec, ks, vs, ctx, label, None{})

# a Maybe field (missing: None)
def rq.m(~X: Data, ~dec: J.js.Json -> Result<&2, &2, A.ae.Err, Maybe<&2, X>>, +ks: List<&2, String>, +vs: List<&2, J.js.Json>, +ctx: String, +label: String) -> Result<&2, &2, A.ae.Err, Maybe<&2, X>>:
  A.ae.field(~Maybe<&2, X>, ~dec, ks, vs, ctx, label, Some{None{}})

# Category: one of the tags
def rq.tags.go(cs: List<&2, T.ty.Cat>) -> List<&2, String>:
  match cs:
    case Nil{}:
      []
    case Con{c, rest}:
      A.ae.show.s(T.ty.cat.name(c)) <> rq.tags.go(rest)

def rq.cat.got(m: Maybe<&2, T.ty.Cat>, +t: String) -> Result<&2, &2, A.ae.Err, T.ty.Cat>:
  match m:
    case Some{c}:
      Done{c}
    case None{}:
      A.ae.no(T.ty.Cat, "parsing Directo.Types.Category failed, expected one of the tags ["
        ++ String.join(rq.tags.go(T.ty.cats()), ",") ++ "], but found tag " ++ A.ae.show.s(t))

def rq.cat(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.Cat>:
  match j:
    case J.js.Str{+t}:
      rq.cat.got(T.ty.cat.of.json(t), t)
    case x:
      A.ae.ctx(T.ty.Cat, "Directo.Types.Category", A.ae.mismatch(T.ty.Cat, "String", x))

# CartItem
def rq.item.ctx() -> String:
  "Directo.Types.CartItem(CartItem)"

def rq.item.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, T.ty.Item>:
  do Result<&2, &2, A.ae.Err, T.ty.Item>:
    p : I.in.I <- rq.f(~I.in.I, ~A.ae.i64, ks, vs, rq.item.ctx(), "ciProductId")
    q : I.in.I <- rq.f(~I.in.I, ~A.ae.i, ks, vs, rq.item.ctx(), "ciQuantity")
    return T.ty.Item{p, q}

def rq.item(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.Item>:
  A.ae.object(~T.ty.Item, ~rq.item.obj, rq.item.ctx(), j)

def rq.items(j: J.js.Json) -> Result<&2, &2, A.ae.Err, List<&2, T.ty.Item>>:
  A.ae.list(~T.ty.Item, ~rq.item, j)

# ShippingAddress
def rq.addr.ctx() -> String:
  "Directo.Types.ShippingAddress(ShippingAddress)"

def rq.addr.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, T.ty.Addr>:
  do Result<&2, &2, A.ae.Err, T.ty.Addr>:
    calle : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "calle")
    numero : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "numero")
    colonia : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "colonia")
    cp : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "codigoPostal")
    ciudad : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "ciudad")
    estado : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.addr.ctx(), "estado")
    refs : Maybe<&2, String> <- rq.m(~String, ~A.ae.mtext, ks, vs, rq.addr.ctx(), "referencias")
    return T.ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}

def rq.addr(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.Addr>:
  A.ae.object(~T.ty.Addr, ~rq.addr.obj, rq.addr.ctx(), j)

# CheckoutReq
def rq.co.ctx() -> String:
  "Directo.Types.CheckoutReq(CheckoutReq)"

def rq.co.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, T.ty.Checkout>:
  do Result<&2, &2, A.ae.Err, T.ty.Checkout>:
    name : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.co.ctx(), "customerName")
    email : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.co.ctx(), "customerEmail")
    phone : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.co.ctx(), "customerPhone")
    addr : T.ty.Addr <- rq.f(~T.ty.Addr, ~rq.addr, ks, vs, rq.co.ctx(), "address")
    items : List<&2, T.ty.Item> <- rq.f(~List<&2, T.ty.Item>, ~rq.items, ks, vs, rq.co.ctx(), "items")
    pr : Maybe<&2, String> <- rq.m(~String, ~A.ae.mtext, ks, vs, rq.co.ctx(), "paymentProvider")
    return T.ty.Checkout{name, email, phone, addr, items, pr}

def rq.co(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.Checkout>:
  A.ae.object(~T.ty.Checkout, ~rq.co.obj, rq.co.ctx(), j)

# ContactReq
def rq.contact.ctx() -> String:
  "Directo.Types.ContactReq(ContactReq)"

def rq.contact.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, T.ty.Contact>:
  do Result<&2, &2, A.ae.Err, T.ty.Contact>:
    n : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.contact.ctx(), "crName")
    e : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.contact.ctx(), "crEmail")
    p : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.contact.ctx(), "crPhone")
    m : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.contact.ctx(), "crMessage")
    return T.ty.Contact{n, e, p, m}

def rq.contact.v(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.Contact>:
  A.ae.object(~T.ty.Contact, ~rq.contact.obj, rq.contact.ctx(), j)

# ProductInput
def rq.pi.ctx() -> String:
  "Directo.Types.ProductInput(ProductInput)"

def rq.pi.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, T.ty.PInput>:
  do Result<&2, &2, A.ae.Err, T.ty.PInput>:
    sku : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.pi.ctx(), "piSku")
    slug : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.pi.ctx(), "piSlug")
    name : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.pi.ctx(), "piName")
    cat : T.ty.Cat <- rq.f(~T.ty.Cat, ~rq.cat, ks, vs, rq.pi.ctx(), "piCategory")
    brand : String <- rq.f(~String, ~A.ae.text, ks, vs, rq.pi.ctx(), "piBrand")
    price : I.in.I <- rq.f(~I.in.I, ~A.ae.i, ks, vs, rq.pi.ctx(), "piPriceCents")
    stock : I.in.I <- rq.f(~I.in.I, ~A.ae.i, ks, vs, rq.pi.ctx(), "piStock")
    weight : Maybe<&2, I.in.I> <- rq.m(~I.in.I, ~A.ae.mi, ks, vs, rq.pi.ctx(), "piWeightGrams")
    image : Maybe<&2, String> <- rq.m(~String, ~A.ae.mtext, ks, vs, rq.pi.ctx(), "piImageUrl")
    active : Bool <- rq.f(~Bool, ~A.ae.bool, ks, vs, rq.pi.ctx(), "piActive")
    return T.ty.PInput{sku, slug, name, cat, brand, price, stock, weight, image, active}

def rq.pi.v(j: J.js.Json) -> Result<&2, &2, A.ae.Err, T.ty.PInput>:
  A.ae.object(~T.ty.PInput, ~rq.pi.obj, rq.pi.ctx(), j)

# LoginRequest, ShipReq: one text field each
def rq.login.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, String>:
  rq.f(~String, ~A.ae.text, ks, vs, "Directo.Types.LoginRequest(LoginRequest)", "lrPassword")

def rq.login.v(j: J.js.Json) -> Result<&2, &2, A.ae.Err, String>:
  A.ae.object(~String, ~rq.login.obj, "Directo.Types.LoginRequest(LoginRequest)", j)

def rq.ship.obj(+ks: List<&2, String>, +vs: List<&2, J.js.Json>) -> Result<&2, &2, A.ae.Err, String>:
  rq.f(~String, ~A.ae.text, ks, vs, "Directo.Types.ShipReq(ShipReq)", "srWaybill")

def rq.ship.v(j: J.js.Json) -> Result<&2, &2, A.ae.Err, String>:
  A.ae.object(~String, ~rq.ship.obj, "Directo.Types.ShipReq(ShipReq)", j)

# The bodies
# ----------

def rq.checkout(+bs: List<&2, U32>) -> Result<&2, &2, String, T.ty.Checkout>:
  A.ae.decode(~T.ty.Checkout, ~rq.co, bs)

def rq.contact(+bs: List<&2, U32>) -> Result<&2, &2, String, T.ty.Contact>:
  A.ae.decode(~T.ty.Contact, ~rq.contact.v, bs)

def rq.pinput(+bs: List<&2, U32>) -> Result<&2, &2, String, T.ty.PInput>:
  A.ae.decode(~T.ty.PInput, ~rq.pi.v, bs)

# the password
def rq.login(+bs: List<&2, U32>) -> Result<&2, &2, String, String>:
  A.ae.decode(~String, ~rq.login.v, bs)

# the waybill
def rq.ship(+bs: List<&2, U32>) -> Result<&2, &2, String, String>:
  A.ae.decode(~String, ~rq.ship.v, bs)

# any JSON value (aeson's Value: only the tokenizer and trailing garbage
# refuse)
def rq.value(+bs: List<&2, U32>) -> Result<&2, &2, String, J.js.Json>:
  A.ae.decode(~J.js.Json, ~A.ae.value, bs)
