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
# A JSON body is taken here as any text (`ap.body()`: the media type is
# checked, nothing else) and read by its handler from the request's bytes
# as aeson reads it (Req.bend), so that one that does not read is answered
# in aeson's words. An id (servant's Int64 capture) is taken as text and
# read by Int.bend, before routing (`ap.ids`): bend-route's TInt reads
# digits into a Nat, and a Nat past 2^48-1 stops the program.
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
  R.rt.Cap{"id", R.rt.TText{}, k}

# a JSON body, read by its handler (Req.bend)
def ap.body() -> C.js.Sh:
  C.js.SMaybe{C.js.SAny{}}

def ap.list(+s: C.js.Sh) -> C.js.Sh:
  C.js.SList{s}

# The storefront and the customer's session (StoreAPI)
def ap.store() -> R.rt.Api:
  ap.or(ap.seg("products", ap.get(ap.list(T.ty.Product.sh()))),
  ap.or(ap.seg("orders", ap.cookie(R.rt.Body{ap.body(), ap.post(T.ty.Placed.sh())})),
  ap.or(ap.seg("orders", R.rt.Cap{"ref", R.rt.TText{}, ap.seg("status", ap.get(C.js.SText{}))}),
  ap.or(ap.seg("payment-config", ap.get(T.ty.PayCfg.sh())),
  ap.or(ap.seg("contact", R.rt.Body{ap.body(), ap.post(ap.nc())}),
  ap.or(ap.seg("auth", ap.seg("config", ap.get(T.ty.AuthCfg.sh()))),
  ap.or(ap.seg("auth", R.rt.Cap{"provider", R.rt.TText{}, ap.seg("login", ap.get(ap.nc()))}),
  ap.or(ap.seg("auth", R.rt.Cap{"provider", R.rt.TText{}, ap.seg("callback", R.rt.Qry{"code", R.rt.TText{}, R.rt.Qry{"state", R.rt.TText{}, ap.get(ap.nc())}})}),
  ap.or(ap.seg("me", ap.cookie(ap.get(T.ty.User.sh()))),
  ap.or(ap.seg("logout", ap.cookie(ap.post(ap.nc()))),
  ap.or(ap.seg("my-orders", ap.cookie(ap.get(ap.list(T.ty.Summary.sh())))),
  ap.or(ap.seg("webhooks", ap.seg("stripe", R.rt.Hdr{"stripe-signature", R.rt.Bytes{ap.post(ap.nc())}})),
        ap.seg("webhooks", ap.seg("mercadopago", R.rt.Hdr{"x-signature", R.rt.Hdr{"x-request-id", R.rt.Body{ap.body(), ap.post(ap.nc())}}}))))))))))))))

# Behind the admin's session (ProtectedAPI: the handlers check it, each
# first, as Api.hs's hoistServer does)
def ap.protected() -> R.rt.Api:
  ap.or(ap.seg("me", ap.get(ap.nc())),
  ap.or(ap.seg("products", ap.get(ap.list(T.ty.Product.sh()))),
  ap.or(ap.seg("products", R.rt.Body{ap.body(), ap.post(T.ty.Product.sh())}),
  ap.or(ap.seg("products", ap.id(R.rt.Body{ap.body(), ap.put(T.ty.Product.sh())})),
  ap.or(ap.seg("products", ap.id(ap.del(ap.nc()))),
  ap.or(ap.seg("orders", R.rt.Qry{"status", R.rt.TText{}, ap.get(ap.list(T.ty.Summary.sh()))}),
  ap.or(ap.seg("orders", ap.id(ap.get(T.ty.Detail.sh()))),
  ap.or(ap.seg("orders", ap.id(ap.seg("guia", ap.get(T.ty.Guia.sh())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("mark-paid", ap.post(ap.nc())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("ship", R.rt.Body{ap.body(), ap.post(ap.nc())}))),
  ap.or(ap.seg("orders", ap.id(ap.seg("complete", ap.post(ap.nc())))),
  ap.or(ap.seg("orders", ap.id(ap.seg("cancel", ap.post(ap.nc())))),
  ap.or(ap.seg("customers", ap.get(ap.list(T.ty.Customer.sh()))),
  ap.or(ap.seg("customers", R.rt.Cap{"email", R.rt.TText{}, ap.seg("orders", ap.get(ap.list(T.ty.Summary.sh())))}),
  ap.or(ap.seg("messages", ap.get(ap.list(T.ty.Message.sh()))),
        ap.seg("messages", ap.id(ap.seg("read", ap.post(ap.nc())))))))))))))))))))

# The admin (AdminAPI)
def ap.admin() -> R.rt.Api:
  ap.or(ap.seg("login", R.rt.Body{ap.body(), ap.post(ap.nc())}),
  ap.or(ap.seg("logout", ap.cookie(ap.post(ap.nc()))),
        ap.cookie(ap.protected())))

# The whole API
def ap.api() -> R.rt.Api:
  ap.seg("api", ap.or(ap.store(), ap.seg("admin", ap.admin())))

def ap.docs() -> String:
  String.join(R.rt.docs(ap.api(), "", ""), "\n")

# Ids, read first
# ---------------
#
# servant reads a route's captures before anything else of it (its method,
# headers, body), and an Int64 capture that does not read is that route's
# 400, the most telling of misses: no other route answers a path an id
# route fits. So an id that does not read is answered first, whatever the
# rest of the request: `ap.ids(api, path)` are the pieces of the path that
# fall on a capture named "id", on every way through the API the path fits.

def ap.seg.at(hit: Bool, more: Unit -> List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match hit:
    case True{}:
      more(Unit{})
    case False{}:
      []

def ap.cons.all(+p: String, ws: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match ws:
    case Nil{}:
      []
    case Con{w, rest}:
      (p <> w) <> ap.cons.all(p, rest)

def ap.cap.at(id: Bool, +p: String, ws: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match id:
    case True{}:
      ap.cons.all(p, ws)
    case False{}:
      ws

def ap.end(done: Bool) -> List<&2, List<&2, String>>:
  match done:
    case True{}:
      [[]]
    case False{}:
      []

# the ways through an API a path fits, each as the pieces its ids take
def ap.ways(a: R.rt.Api, +ps: List<&2, String>) -> List<&2, List<&2, String>>:
  match a ps:
    case R.rt.Seg{+s, k} Con{+p, rest}:
      ap.seg.at(String.eq(s, p), u => ap.ways(k, rest))
    case R.rt.Seg{s, k} Nil{}:
      []
    case R.rt.Cap{+n, t, k} Con{+p, rest}:
      ap.cap.at(String.eq(n, "id"), p, ap.ways(k, rest))
    case R.rt.Cap{n, t, k} Nil{}:
      []
    case R.rt.Qry{n, t, k} qs:
      ap.ways(k, qs)
    case R.rt.Hdr{n, k} qs:
      ap.ways(k, qs)
    case R.rt.Peer{k} qs:
      ap.ways(k, qs)
    case R.rt.Body{s, k} qs:
      ap.ways(k, qs)
    case R.rt.Bytes{k} qs:
      ap.ways(k, qs)
    case R.rt.Verb{m, s} qs:
      ap.end(R.rt.done(qs))
    case R.rt.Raw{} qs:
      [[]]
    case R.rt.Alt{x, y} qs:
      List.append(&2, List<&2, String>, ap.ways(x, qs), ap.ways(y, qs))
    case R.rt.Nothing{} qs:
      []

# the pieces of a path that the API's ids take
def ap.ids(+ps: List<&2, String>) -> List<&2, String>:
  List.concat(&2, String, ap.ways(ap.api(), ps))
