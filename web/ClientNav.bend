import Base
import ../shared/Types.bend as T
import ./ClientTypes.bend as K
import ../../bend-json/Json.bend as J
import ../../bend-text/Text.bend as X

# ClientNav: the storefront's places and its cart, as client/Main.hs has
# them: the seven category pages, the views written as the location's hash
# and read back from it, and the cart's operations.
#
# Every def is prefixed `cn.` (a program's defs share one namespace).

def cn.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

# The seven category pages (infoPages): slug, menu text, title, paragraphs,
# category
# -------------------------------------------------------------------------

type cn.Info is Data:
  cn.Info{+slug: String, +nav: String, +title: String, +paras: List<&2, String>, +cat: T.ty.Cat}

def cn.infos() -> List<&2, cn.Info>:
  [cn.Info{"lavadoras", "Lavadoras",
     "Asegura tu compostura con refacciones para lavadoras originales",
     ["En Directo contamos con un amplio surtido de refacciones para lavadoras, por lo que con nosotros encontrarás desde agitadores, bandas, bombas, flechas, transmisiones y poleas hasta válvulas de todas las marcas.",
      "Ya sean modelos recientes o antiguos, contamos con cualquier refacción para lavadoras, incluidas tarjetas electrónicas de todas las marcas."],
     T.ty.Lavadoras{}},
   cn.Info{"secadoras", "Secadoras",
     "Óptimos resultados con nuestras refacciones para secadoras",
     ["Si de refacciones para secadoras se trata, en Directo encontrarás cualquier tipo de banda para secadora, ignitores, espreas, motores, fieltros, deslizadores, ductos y trampas de pelusa para el cuidado de las prendas.",
      "Sea cual sea la marca de tu secadora, contamos con todas las tarjetas electrónicas, sensores y termostatos que tu equipo necesita."],
     T.ty.Secadoras{}},
   cn.Info{"refrigeradores-domesticos", "Refrigeradores Domésticos",
     "Mejora su vida útil con refacciones para refrigeración de calidad",
     ["¿Necesitas refacciones para refrigeración? Las puedes encontrar en Directo: tenemos desde tarjetas electrónicas, focos, apagadores, controles y gases refrigerantes hasta tubería de cobre, soldadura, tanques y boquillas para soldar, manifolds, motores condensadores, aspas de aluminio y plástico, válvulas de expansión, gas R-600, gas R-290, aceites y deshidratadores."],
     T.ty.Refrigeradores{}},
   cn.Info{"aire-acondicionado", "Aire Acondicionado",
     "¡Refacciones para aire acondicionado originales!",
     ["Para tu comodidad, en Directo contamos con minisplits marca Whirlpool en voltajes de 110 y 220, tanto de solo frío como de frío/calor, además de sus refacciones."],
     T.ty.AiresAcondicionados{}},
   cn.Info{"extractores-de-aire", "Extractores de Aire",
     "Tenemos todo tipo de refacciones para extractores de aire",
     ["Si de extractores de aire y sus refacciones se trata, en Directo tenemos los equipos y sus piezas originales: extractores centrífugos de 4 a 10 pulgadas, extractores axiales de 20 a 50 cm de diámetro, baleros, capacitores de arranque y trabajo, aspas y turbinas."],
     T.ty.Extractores{}},
   cn.Info{"licuadoras-y-enseres-menores", "Licuadoras y Enseres Menores",
     "Conoce las refacciones para electrodomésticos originales y genéricas",
     ["Somos especialistas en refacciones para electrodomésticos. Si te dedicas a la reparación de licuadoras y enseres menores, en Directo podrás encontrar diafragmas, cuchillas, coples, vasos (de plástico y de cristal), carbones y apagadores, entre otros."],
     T.ty.Licuadoras{}},
   cn.Info{"motores-y-bombas", "Motores y Bombas",
     "Asesoría profesional en refacciones para motores y bombas",
     ["En Directo encontrarás bombas monofásicas marca Siemens de ¼ a 3 hp y motores monofásicos de ½ a 2 hp Siemens, así como sus refacciones."],
     T.ty.MotoresYBombas{}}]

def cn.info.slug(i: cn.Info) -> String:
  match i:
    case cn.Info{s, n, t, ps, c}:
      s

def cn.info.find(xs: List<&2, cn.Info>, +s: String) -> Maybe<&2, cn.Info>:
  match xs:
    case Nil{}:
      None{}
    case Con{+i, rest}:
      cn.if(Maybe<&2, cn.Info>, String.eq(cn.info.slug(i), s), u => Some{i}, u => cn.info.find(rest, s))

# infoBySlug
def cn.info(+s: String) -> Maybe<&2, cn.Info>:
  cn.info.find(cn.infos(), s)

# The hash (viewToHash, hashToView)
# ---------------------------------

def cn.hash(v: K.ck.V) -> String:
  match v:
    case K.ck.VInicio{}:
      "/"
    case K.ck.VInfo{s}:
      "/" ++ s
    case K.ck.VTienda{None{}}:
      "/tienda"
    case K.ck.VTienda{Some{c}}:
      "/tienda?categoria=" ++ T.ty.cat.name(c)
    case K.ck.VProducto{s}:
      "/producto/" ++ s
    case K.ck.VContacto{}:
      "/contacto"
    case K.ck.VCarrito{}:
      "/carrito"
    case K.ck.VCheckout{}:
      "/checkout"
    case K.ck.VConfirmacion{}:
      "/confirmacion"
    case K.ck.VCuenta{}:
      "/cuenta"
    case K.ck.VPago{k, r}:
      "/pago/" ++ k ++ "?ref=" ++ r

def cn.upto.at(stop: Bool, c: Char, t: String, more: Unit -> String) -> String:
  match stop:
    case True{}:
      ""
    case False{}:
      SCon{c, more(Unit{})}

# what s holds before its first "?" (T.takeWhile (/= '?'))
def cn.upto(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, +t}:
      cn.upto.at(U32.is_eq(c, 63), Chr{c}, t, u => cn.upto(t))

def cn.from.at(stop: Bool, c: Char, t: String, more: Unit -> String) -> String:
  match stop:
    case True{}:
      SCon{c, t}
    case False{}:
      more(Unit{})

# s from its first "?" on (T.dropWhile (/= '?'))
def cn.from(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, +t}:
      cn.from.at(U32.is_eq(c, 63), Chr{c}, t, u => cn.from(t))

def cn.pay.kind(+k: String) -> Bool:
  String.eq(k, "exito") || String.eq(k, "error") || String.eq(k, "pendiente")

def cn.pay.got(+kind: String, +ref: String) -> Maybe<&2, K.ck.V>:
  cn.if(Maybe<&2, K.ck.V>, cn.pay.kind(kind) && Bool.not(String.is_empty(ref)), u => Some{K.ck.VPago{kind, ref}}, u => None{})

def cn.pay.two(t: X.tx.Two) -> Maybe<&2, K.ck.V>:
  match t:
    case X.tx.Two{+kind, +q}:
      cn.pay.got(kind, Maybe.default(&2, String, X.tx.strip.prefix("?ref=", q), ""))

def cn.pay.rest(m: Maybe<&2, String>) -> Maybe<&2, K.ck.V>:
  match m:
    case None{}:
      None{}
    case Some{+rest}:
      cn.pay.two(X.tx.break.on("?", rest))

# parsePayHash
def cn.pay(+h: String) -> Maybe<&2, K.ck.V>:
  cn.pay.rest(X.tx.strip.prefix("/pago/", h))

def cn.or(m: Maybe<&2, K.ck.V>, more: Unit -> K.ck.V) -> K.ck.V:
  match m:
    case Some{v}:
      v
    case None{}:
      more(Unit{})

def cn.prod(m: Maybe<&2, String>) -> Maybe<&2, K.ck.V>:
  match m:
    case None{}:
      None{}
    case Some{s}:
      Some{K.ck.VProducto{s}}

def cn.cat.q(m: Maybe<&2, String>) -> Maybe<&2, T.ty.Cat>:
  match m:
    case None{}:
      None{}
    case Some{+t}:
      T.ty.cat.read(t)

def cn.info.v(m: Maybe<&2, cn.Info>) -> Maybe<&2, K.ck.V>:
  match m:
    case None{}:
      None{}
    case Some{cn.Info{s, n, t, ps, c}}:
      Some{K.ck.VInfo{s}}

def cn.info.of(m: Maybe<&2, String>) -> Maybe<&2, K.ck.V>:
  match m:
    case None{}:
      None{}
    case Some{rest}:
      cn.info.v(cn.info(cn.upto(rest)))

def cn.view.rest(+h: String) -> K.ck.V:
  cn.if(K.ck.V, String.starts_with(h, "/cuenta"), u => K.ck.VCuenta{},
  u => cn.if(K.ck.V, String.eq(h, "/carrito"), v => K.ck.VCarrito{},
  v => cn.if(K.ck.V, String.eq(h, "/contacto"), w => K.ck.VContacto{},
  w => cn.or(cn.prod(X.tx.strip.prefix("/producto/", h)),
  x => cn.if(K.ck.V, String.starts_with(h, "/tienda"), y => K.ck.VTienda{cn.cat.q(X.tx.strip.prefix("categoria=", String.drop(cn.from(h), 1n)))},
  y => cn.or(cn.info.of(X.tx.strip.prefix("/", h)), z => K.ck.VInicio{}))))))

def cn.view.at(+h: String) -> K.ck.V:
  cn.or(cn.pay(h), u => cn.view.rest(h))

# the view a location's hash names (hashToView)
def cn.view(+h: String) -> K.ck.V:
  cn.view.at(Maybe.default(&2, String, X.tx.strip.prefix("#", h), h))

# a navigation's target, written as its hash in an input's tag: the hash
# read back, and the two views it does not name
def cn.nav(+h: String) -> K.ck.V:
  cn.if(K.ck.V, String.eq(h, "/checkout"), u => K.ck.VCheckout{},
  u => cn.if(K.ck.V, String.eq(h, "/confirmacion"), v => K.ck.VConfirmacion{}, v => cn.view(h)))

# The cart (Cart: a Map Int64 Int, as its lines in the ids' order)
# ----------------------------------------------------------------

def cn.add.at(+pid: Nat, +q: Nat, +p: Nat, +n: Nat, +rest: List<&2, K.ck.Ln>, more: Unit -> List<&2, K.ck.Ln>) -> List<&2, K.ck.Ln>:
  cn.if(List<&2, K.ck.Ln>, Nat.is_eq(p, pid), u => K.ck.Ln{p, Nat.add(n, q)} <> rest,
    u => cn.if(List<&2, K.ck.Ln>, Nat.is_gt(p, pid), v => K.ck.Ln{pid, q} <> (K.ck.Ln{p, n} <> rest), v => K.ck.Ln{p, n} <> more(Unit{})))

# AddQty: q more of pid (insertWith (+))
def cn.add(xs: List<&2, K.ck.Ln>, +pid: Nat, +q: Nat) -> List<&2, K.ck.Ln>:
  match xs:
    case Nil{}:
      [K.ck.Ln{pid, q}]
    case Con{K.ck.Ln{+p, +n}, +rest}:
      cn.add.at(pid, q, p, n, rest, u => cn.add(rest, pid, q))

def cn.rm.at(same: Bool, l: K.ck.Ln, rest: List<&2, K.ck.Ln>) -> List<&2, K.ck.Ln>:
  match same:
    case True{}:
      rest
    case False{}:
      l <> rest

# Remove
def cn.rm(xs: List<&2, K.ck.Ln>, +pid: Nat) -> List<&2, K.ck.Ln>:
  match xs:
    case Nil{}:
      []
    case Con{K.ck.Ln{+p, n}, rest}:
      cn.rm.at(Nat.is_eq(p, pid), K.ck.Ln{p, n}, cn.rm(rest, pid))

# SetQty: none (or fewer) is the line removed
def cn.set(+xs: List<&2, K.ck.Ln>, +pid: Nat, +q: Nat) -> List<&2, K.ck.Ln>:
  cn.if(List<&2, K.ck.Ln>, Nat.is_eq(q, 0n), u => cn.rm(xs, pid), u => cn.add(cn.rm(xs, pid), pid, q))

# the pieces in it (M.foldr (+) 0)
def cn.count(xs: List<&2, K.ck.Ln>) -> Nat:
  match xs:
    case Nil{}:
      0n
    case Con{K.ck.Ln{p, n}, rest}:
      Nat.add(n, cn.count(rest))

def cn.lookup.at(same: Bool, +n: Nat, more: Unit -> Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match same:
    case True{}:
      Some{n}
    case False{}:
      more(Unit{})

def cn.lookup(xs: List<&2, K.ck.Ln>, +pid: Nat) -> Maybe<&2, Nat>:
  match xs:
    case Nil{}:
      None{}
    case Con{K.ck.Ln{+p, +n}, rest}:
      cn.lookup.at(Nat.is_eq(p, pid), n, u => cn.lookup(rest, pid))

# what localStorage keeps: aeson's JSON of the Map ({"1":2,...})
def cn.cart.keys(xs: List<&2, K.ck.Ln>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{K.ck.Ln{p, n}, rest}:
      Nat.show(p) <> cn.cart.keys(rest)

def cn.cart.vals(xs: List<&2, K.ck.Ln>) -> List<&2, J.js.Json>:
  match xs:
    case Nil{}:
      []
    case Con{K.ck.Ln{p, n}, rest}:
      J.js.nat(n) <> cn.cart.vals(rest)

def cn.cart.json(+xs: List<&2, K.ck.Ln>) -> String:
  J.js.show(J.js.Obj{cn.cart.keys(xs), cn.cart.vals(xs)})

def cn.cart.put(+p: Nat, +q: Nat, m: Maybe<&2, List<&2, K.ck.Ln>>) -> Maybe<&2, List<&2, K.ck.Ln>>:
  match m:
    case None{}:
      None{}
    case Some{+xs}:
      Some{cn.set(xs, p, q)}

def cn.cart.n(+p: Nat, m: Maybe<&2, Nat>, more: Nat -> Maybe<&2, List<&2, K.ck.Ln>>) -> Maybe<&2, List<&2, K.ck.Ln>>:
  match m:
    case None{}:
      None{}
    case Some{+q}:
      cn.cart.put(p, q, more(p))

def cn.cart.one(m: Maybe<&2, Nat>, j: J.js.Json, more: Nat -> Maybe<&2, List<&2, K.ck.Ln>>) -> Maybe<&2, List<&2, K.ck.Ln>>:
  match m j:
    case Some{+p} J.js.Number{n}:
      cn.cart.n(p, J.js.n.whole(n), more)
    case x y:
      None{}

# a key's id: digits only, as a Nat holds them (at most 14)
def cn.cart.key(+k: String) -> Maybe<&2, Nat>:
  cn.if(Maybe<&2, Nat>, Nat.is_le(String.length(k), 14n) && Bool.not(String.is_empty(k)) && X.tx.digits(k), u => Nat.read(k), u => None{})

def cn.cart.go(ks: List<&2, String>, vs: List<&2, J.js.Json>) -> Maybe<&2, List<&2, K.ck.Ln>>:
  match ks vs:
    case Nil{} Nil{}:
      Some{[]}
    case Con{+k, kt} Con{v, vt}:
      cn.cart.one(cn.cart.key(k), v, p => cn.cart.go(kt, vt))
    case x y:
      None{}

def cn.cart.of(m: Maybe<&2, J.js.Json>) -> List<&2, K.ck.Ln>:
  match m:
    case Some{J.js.Obj{ks, vs}}:
      Maybe.default(&2, List<&2, K.ck.Ln>, cn.cart.go(ks, vs), [])
    case x:
      []

# the cart kept, read back (decodeStrict: what does not read is empty)
def cn.cart.read(+s: String) -> List<&2, K.ck.Ln>:
  cn.cart.of(J.js.parse(s))
