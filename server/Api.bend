import Base
import ../shared/Types.bend as T
import ../../bend-json/Codec.bend as C
import ../../bend-route/Route.bend as R

# Api: the HTTP API (Api.hs) as a bend-route value: the storefront and the
# customer's session, then the admin's, under /api, in Api.hs's order (a
# choice is tried left to right, so the order is servant's). What each
# route reads and answers is Types.bend's shapes; Main.bend's handlers are
# a server of this API's type, `R.rt.Server(ap.api())`, computed from it.
#
# A route Api.hs answers with NoContent, a redirect or an error is written
# here as answering any JSON (`ap.nc()`): its handler answers with a status
# and headers of its own (Main.bend's `sv.nc`, `sv.redirect`).
#
# Every def is prefixed `ap.` (a program's defs share one namespace).

def ap.nc() -> C.js.Sh:
  C.js.SAny{}

def ap.seg(+s: String, +k: R.rt.Api) -> R.rt.Api:
  R.rt.Seg{s, k}

def ap.cookie(+k: R.rt.Api) -> R.rt.Api:
  R.rt.Hdr{"cookie", k}

def ap.get(+s: C.js.Sh) -> R.rt.Api:
  R.rt.Verb{"GET", s}

def ap.post(+s: C.js.Sh) -> R.rt.Api:
  R.rt.Verb{"POST", s}

def ap.put(+s: C.js.Sh) -> R.rt.Api:
  R.rt.Verb{"PUT", s}

def ap.del(+s: C.js.Sh) -> R.rt.Api:
  R.rt.Verb{"DELETE", s}

def ap.or(+a: R.rt.Api, +b: R.rt.Api) -> R.rt.Api:
  R.rt.Alt{a, b}

def ap.id(+k: R.rt.Api) -> R.rt.Api:
  R.rt.Cap{"id", R.rt.TInt{}, k}

def ap.list(+s: C.js.Sh) -> C.js.Sh:
  C.js.SList{s}

# The storefront and the customer's session (StoreAPI)
def ap.store() -> R.rt.Api:
  ap.or(ap.seg("products", ap.get(ap.list(T.ty.Product.sh()))),
  ap.or(ap.seg("orders", ap.cookie(R.rt.Body{T.ty.Checkout.sh(), ap.post(T.ty.Placed.sh())})),
  ap.or(ap.seg("orders", R.rt.Cap{"ref", R.rt.TText{}, ap.seg("status", ap.get(C.js.SText{}))}),
  ap.or(ap.seg("payment-config", ap.get(T.ty.PayCfg.sh())),
  ap.or(ap.seg("contact", R.rt.Body{T.ty.Contact.sh(), ap.post(ap.nc())}),
  ap.or(ap.seg("auth", ap.seg("config", ap.get(T.ty.AuthCfg.sh()))),
  ap.or(ap.seg("auth", R.rt.Cap{"provider", R.rt.TText{}, ap.seg("login", ap.get(ap.nc()))}),
  ap.or(ap.seg("auth", R.rt.Cap{"provider", R.rt.TText{}, ap.seg("callback", R.rt.Qry{"code", R.rt.TText{}, R.rt.Qry{"state", R.rt.TText{}, ap.get(ap.nc())}})}),
  ap.or(ap.seg("me", ap.cookie(ap.get(T.ty.User.sh()))),
  ap.or(ap.seg("logout", ap.cookie(ap.post(ap.nc()))),
  ap.or(ap.seg("my-orders", ap.cookie(ap.get(ap.list(T.ty.Summary.sh())))),
  ap.or(ap.seg("webhooks", ap.seg("stripe", R.rt.Hdr{"stripe-signature", R.rt.Bytes{ap.post(ap.nc())}})),
        ap.seg("webhooks", ap.seg("mercadopago", R.rt.Hdr{"x-signature", R.rt.Hdr{"x-request-id", R.rt.Body{C.js.SAny{}, ap.post(ap.nc())}}}))))))))))))))

# Behind the admin's session (ProtectedAPI: the handlers check it, each
# first, as Api.hs's hoistServer does)
def ap.protected() -> R.rt.Api:
  ap.or(ap.seg("me", ap.get(ap.nc())),
  ap.or(ap.seg("products", ap.get(ap.list(T.ty.Product.sh()))),
  ap.or(ap.seg("products", R.rt.Body{T.ty.PInput.sh(), ap.post(T.ty.Product.sh())}),
  ap.or(ap.seg("products", ap.id(R.rt.Body{T.ty.PInput.sh(), ap.put(T.ty.Product.sh())})),
  ap.or(ap.seg("products", ap.id(ap.del(ap.nc()))),
  ap.or(ap.seg("orders", R.rt.Qry{"status", R.rt.TText{}, ap.get(ap.list(T.ty.Summary.sh()))}),
  ap.or(ap.seg("orders", ap.id(ap.get(T.ty.Detail.sh()))),
  ap.or(ap.seg("orders", ap.id(ap.seg("guia", ap.get(T.ty.Guia.sh())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("mark-paid", ap.post(ap.nc())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("ship", R.rt.Body{T.ty.Ship.sh(), ap.post(ap.nc())}))),
  ap.or(ap.seg("orders", ap.id(ap.seg("complete", ap.post(ap.nc())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("cancel", ap.post(ap.nc())))),
  ap.or(ap.seg("customers", ap.get(ap.list(T.ty.Customer.sh()))),
  ap.or(ap.seg("customers", R.rt.Cap{"email", R.rt.TText{}, ap.seg("orders", ap.get(ap.list(T.ty.Summary.sh())))}),
  ap.or(ap.seg("messages", ap.get(ap.list(T.ty.Message.sh()))),
        ap.seg("messages", ap.id(ap.seg("read", ap.post(ap.nc())))))))))))))))))))

# The admin (AdminAPI)
def ap.admin() -> R.rt.Api:
  ap.or(ap.seg("login", R.rt.Body{T.ty.Login.sh(), ap.post(ap.nc())}),
  ap.or(ap.seg("logout", ap.cookie(ap.post(ap.nc()))),
        ap.cookie(ap.protected())))

# The whole API
def ap.api() -> R.rt.Api:
  ap.seg("api", ap.or(ap.store(), ap.seg("admin", ap.admin())))

def ap.docs() -> String:
  String.join(R.rt.docs(ap.api(), "", ""), "\n")
