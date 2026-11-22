import Base
import ../shared/Types.bend as T
import ./Common.bend as M
import ./ClientTypes.bend as K
import ./ClientState.bend as S
import ./ClientNav.bend as N
import ../../bend-frp/Web.bend as W

# ClientView: what the storefront shows, a function of its state: the
# header, the view shown (client/Main.hs's views, each its widget's elements,
# classes and words) and the footer. client/Main.hs keeps every view mounted
# and hides the others; here only the one shown is built.
#
# Every def is prefixed `cv.` (a program's defs share one namespace).

def cv.if(-A: Data, b: Bool, t: Unit -> A, e: Unit -> A) -> A:
  match b:
    case True{}:
      t(Unit{})
    case False{}:
      e(Unit{})

def cv.t(s: String) -> W.Html:
  W.text(s)

# the tag of a navigation to v
def cv.nav(v: K.ck.V) -> String:
  "nav:" ++ N.cn.hash(v)

def cv.navlink(+label: String, v: K.ck.V) -> W.Html:
  M.cm.btn("navlink", cv.nav(v), [cv.t(label)])

def cv.tel() -> String:
  "tel:" ++ M.cm.digits(T.ty.store.phone())

# brandLabel
def cv.brand(+b: String) -> String:
  cv.if(String, String.is_empty(b), u => "Genérica / multimarca", u => b)

def cv.texts(+c: String, xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      M.cm.el("span", c, [cv.t(x)]) <> cv.texts(c, rest)

# The header
# ----------

def cv.info.links(xs: List<&2, N.cn.Info>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{N.cn.Info{+slug, +nav, t, ps, c}, rest}:
      cv.navlink(nav, K.ck.VInfo{slug}) <> cv.info.links(rest)

def cv.first.word(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      cv.if(String, U32.is_eq(c, 32), u => "", u => SCon{Chr{c}, cv.first.word(t)})

def cv.who(m: Maybe<&2, T.ty.User>) -> String:
  match m:
    case None{}:
      "Entrar"
    case Some{T.ty.User{n, e}}:
      cv.first.word(n)

def cv.badge(+n: Nat) -> List<&2, W.Html>:
  cv.if(List<&2, W.Html>, Nat.is_gt(n, 0n), u => [M.cm.el("span", "cartbadge", [cv.t(Nat.show(n))])], u => [])

def cv.header(+s: S.cs.S) -> W.Html:
  M.cm.el("header", "cabecera", [M.cm.el("div", "cabecera-in",
    [W.el("a", [W.cls("logo"), W.Prop{"href", "#/"}, W.On{"click", cv.nav(K.ck.VInicio{})}],
       [M.cm.el("span", "logo-marca display", [cv.t("Directo")]),
        M.cm.el("span", "logo-sub", [cv.t("Refacciones para electrodomésticos · Querétaro")])]),
     M.cm.el("nav", "navprincipal",
       [cv.navlink("Inicio", K.ck.VInicio{}),
        M.cm.el("div", "menu-refacciones",
          [W.el("button", [W.cls("navlink menu-btn")], [cv.t("Refacciones"), M.cm.el("span", "caret", [cv.t("▾")])]),
           M.cm.el("div", "menu-lista", cv.info.links(N.cn.infos()))]),
        cv.navlink("Tienda", K.ck.VTienda{None{}}),
        cv.navlink("Contacto", K.ck.VContacto{})]),
     M.cm.el("div", "cabecera-acciones",
       [W.el("a", [W.cls("tel mono"), W.Prop{"href", cv.tel()}], [cv.t(T.ty.store.phone())]),
        M.cm.btn("navlink cuenta-btn", cv.nav(K.ck.VCuenta{}), [cv.t(cv.who(S.cs.user(s)))]),
        M.cm.btn("carrito-btn", cv.nav(K.ck.VCarrito{}), cv.t("Carrito") <> cv.badge(N.cn.count(S.cs.cart(s))))])])])

# A product's card (productCardFull)
# ----------------------------------

def cv.photo(m: Maybe<&2, String>, +alt: String, +none: String, lazy: Bool) -> W.Html:
  match m lazy:
    case Some{u} True{}:
      W.el("img", [W.Prop{"src", u}, W.Prop{"alt", alt}, W.Prop{"loading", "lazy"}], [])
    case Some{u} False{}:
      W.el("img", [W.Prop{"src", u}, W.Prop{"alt", alt}], [])
    case None{} x:
      M.cm.el("span", "sinfoto", [cv.t(none)])

def cv.stock.card(+n: Nat) -> String:
  cv.if(String, Nat.is_gt(n, 0n), u => "En existencia: " ++ Nat.show(n), u => "Agotado — pregunta en mostrador")

def cv.card(p: T.ty.Product) -> W.Html:
  match p:
    case T.ty.Product{+id, sku, +slug, +name, cat, brand, +price, +stock, weight, image, active}:
      M.cm.el("div", "card",
        [W.el("div", [W.cls("foto"), W.On{"click", cv.nav(K.ck.VProducto{slug})}],
           [M.cm.el("span", "sku", [cv.t(sku)]), cv.photo(image, name, "Foto en mostrador", True{})]),
         M.cm.el("div", "cuerpo",
           [M.cm.el("div", "cat", [cv.t(T.ty.cat.label(cat))]),
            W.el("div", [W.cls("nm"), W.On{"click", cv.nav(K.ck.VProducto{slug})}], [cv.t(name)]),
            M.cm.el("div", "br", [cv.t(cv.brand(brand))]),
            M.cm.el("div", "pr", [cv.t(M.cm.mxn(price))]),
            M.cm.el("div", "st", [cv.t(cv.stock.card(stock))]),
            W.el("button", List.append(&2, W.Attr, M.cm.disabled(Nat.is_eq(stock, 0n)), [W.On{"click", "add:" ++ Nat.show(id)}]),
              [cv.t("Agregar al carrito")])])])

def cv.cards(ps: List<&2, T.ty.Product>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      cv.card(p) <> cv.cards(rest)

# the cards, or a word when there are none
def cv.grid(ps: List<&2, T.ty.Product>, +none: String) -> W.Html:
  match ps:
    case Nil{}:
      M.cm.el("div", "grid", [M.cm.el("p", "muted", [cv.t(none)])])
    case Con{p, rest}:
      M.cm.el("div", "grid", cv.cards(Con{p, rest}))

def cv.eyebrow(+s: String) -> W.Html:
  M.cm.el("p", "eyebrow", [cv.t(s)])

def cv.title(+tag: String, +s: String) -> W.Html:
  M.cm.el(tag, "display seccion-titulo", [cv.t(s)])

# Inicio
# ------

type cv.Esp is Data:
  cv.Esp{+label: String, +cat: Maybe<&2, T.ty.Cat>}

def cv.esps() -> List<&2, cv.Esp>:
  [cv.Esp{"Refacciones para refrigeradores", Some{T.ty.Refrigeradores{}}},
   cv.Esp{"Refacciones para lavadoras", Some{T.ty.Lavadoras{}}},
   cv.Esp{"Gases refrigerantes", Some{T.ty.Refrigeradores{}}},
   cv.Esp{"Gases ecológicos", Some{T.ty.Refrigeradores{}}},
   cv.Esp{"Refacciones para licuadoras", Some{T.ty.Licuadoras{}}},
   cv.Esp{"Refacciones para secadoras", Some{T.ty.Secadoras{}}},
   cv.Esp{"Unidades condensadoras", Some{T.ty.Refrigeradores{}}},
   cv.Esp{"Controles", None{}}]

def cv.esp.btns(xs: List<&2, cv.Esp>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{cv.Esp{l, c}, rest}:
      M.cm.btn("especialidad", cv.nav(K.ck.VTienda{c}), [M.cm.el("span", "esp-marca", [cv.t("●")]), cv.t(l)]) <> cv.esp.btns(rest)

def cv.inicio(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "hero", [M.cm.el("div", "hero-in",
     [M.cm.el("p", "eyebrow hero-eyebrow", [cv.t("Desde 1983 · Querétaro, Qro.")]),
      M.cm.el("h1", "display hero-titulo", [cv.t("Refacciones para electrodomésticos a los precios más accesibles")]),
      M.cm.el("p", "hero-sub", [cv.t("Piezas originales para las marcas GE, Easy, Whirlpool, Acros, LG, Daewoo, Samsung, Westinghouse, Maytag y Koblenz — con asesoría técnica en el mostrador y envíos a todo México.")]),
      M.cm.el("div", "hero-ctas",
        [M.cm.btn("cta", cv.nav(K.ck.VTienda{None{}}), [cv.t("Ver tienda")]),
         M.cm.btn("cta contorno claro", cv.nav(K.ck.VContacto{}), [cv.t("Contáctanos")])])])]),
   M.cm.el("section", "seccion",
     [cv.eyebrow("La casa"), cv.title("h2", "Más de 43 años surtiendo el mostrador"),
      M.cm.el("div", "dos-cols",
        [W.el("div", [], [W.el("p", [], [cv.t("Somos una empresa mexicana con más de 43 años dedicados a la comercialización y distribución de refacciones para electrodomésticos, con disponibilidad de stock los 365 días del año y el precio más accesible del mercado.")]),
           W.el("p", [], [cv.t("¡No busques más! Llámanos o visítanos para recibir asesoría técnica especializada y refacciones originales.")])]),
         M.cm.el("div", "marcas", cv.texts("marca-chip", ["GE", "Easy", "Whirlpool", "Acros", "LG", "Daewoo", "Samsung", "Westinghouse", "Maytag", "Koblenz"]))])]),
   M.cm.el("section", "seccion",
     [cv.eyebrow("Especialidades"), cv.title("h2", "Lo que encuentras en el mostrador"),
      M.cm.el("div", "especialidades", cv.esp.btns(cv.esps()))]),
   M.cm.el("section", "seccion",
     [cv.eyebrow("Del catálogo"), cv.title("h2", "Nuestros productos"),
      M.cm.el("div", "grid", cv.cards(List.take(&2, T.ty.Product, S.cs.products(s), 8n))),
      M.cm.el("div", "centrado", [M.cm.btn("cta contorno", cv.nav(K.ck.VTienda{None{}}), [cv.t("Ver toda la tienda")])])]),
   M.cm.el("section", "seccion pagos",
     [cv.eyebrow("Formas de pago"), cv.title("h2", "Aceptamos"),
      M.cm.el("p", "pagos-grupo", [cv.t("Paga en línea")]),
      M.cm.el("div", "pagos-lista", cv.texts("pago-chip", ["Visa", "Mastercard", "AMEX", "Tarjeta de Débito", "Apple Pay", "Google Pay", "Oxxo", "SPEI", "Mercado Pago", "Meses sin intereses"])),
      M.cm.el("p", "pagos-grupo", [cv.t("En el mostrador")]),
      M.cm.el("div", "pagos-lista", cv.texts("pago-chip", ["Efectivo", "Tarjeta de Crédito", "Tarjeta de Débito", "Carnet", "Transferencia", "Depósito", "Cheque", "Vales", "PayPal", "CoDi", "Seven Eleven", "Samsung Pay", "Claro Pay", "Baz"]))])]

# The category pages
# ------------------

def cv.of.cat.at(same: Bool, p: T.ty.Product, rest: List<&2, T.ty.Product>) -> List<&2, T.ty.Product>:
  match same:
    case True{}:
      p <> rest
    case False{}:
      rest

def cv.product.cat(p: T.ty.Product) -> T.ty.Cat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      cat

# the products of a category
def cv.of.cat(ps: List<&2, T.ty.Product>, +c: T.ty.Cat) -> List<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      cv.of.cat.at(T.ty.cat.eq(cv.product.cat(p), c), p, cv.of.cat(rest, c))

def cv.paras(xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      W.el("p", [], [cv.t(x)]) <> cv.paras(rest)

def cv.info.page(+s: S.cs.S, m: Maybe<&2, N.cn.Info>) -> List<&2, W.Html>:
  match m:
    case None{}:
      []
    case Some{N.cn.Info{slug, +nav, title, paras, +cat}}:
      [M.cm.el("section", "seccion",
         [cv.eyebrow("Refacciones · " ++ nav), cv.title("h1", title), M.cm.el("div", "prosa", cv.paras(paras))]),
       M.cm.el("section", "seccion",
         [cv.eyebrow("En existencia"),
          cv.grid(List.take(&2, T.ty.Product, cv.of.cat(S.cs.products(s), cat), 8n), "Consulta existencias de esta línea por teléfono o en el mostrador."),
          M.cm.el("div", "centrado", [M.cm.btn("cta contorno", cv.nav(K.ck.VTienda{Some{cat}}), [cv.t("Ver todo en " ++ T.ty.cat.label(cat))])])])]

# The store (tienda)
# ------------------

def cv.matches(+q: String, p: T.ty.Product) -> Bool:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      M.cm.infix(q, M.cm.lower(name)) || M.cm.infix(q, M.cm.lower(brand)) || M.cm.infix(q, M.cm.lower(sku))

def cv.in.cat(m: Maybe<&2, T.ty.Cat>, +p: T.ty.Product) -> Bool:
  match m:
    case None{}:
      True{}
    case Some{c}:
      T.ty.cat.eq(cv.product.cat(p), c)

def cv.keep.at(ok: Bool, p: T.ty.Product, rest: List<&2, T.ty.Product>) -> List<&2, T.ty.Product>:
  match ok:
    case True{}:
      p <> rest
    case False{}:
      rest

def cv.keep(ps: List<&2, T.ty.Product>, +q: String, +m: Maybe<&2, T.ty.Cat>) -> List<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      cv.keep.at(cv.in.cat(m, p) && (String.is_empty(q) || cv.matches(q, p)), p, cv.keep(rest, q, m))

# filterProducts: the category's, whose name, brand or SKU holds the search
# (both in lower case, the search stripped)
def cv.visible(ps: List<&2, T.ty.Product>, +q: String, +m: Maybe<&2, T.ty.Cat>) -> List<&2, T.ty.Product>:
  cv.keep(ps, M.cm.lower(String.trim(q)), m)

def cv.same.cat(a: Maybe<&2, T.ty.Cat>, b: Maybe<&2, T.ty.Cat>) -> Bool:
  match a b:
    case None{} None{}:
      True{}
    case Some{x} Some{y}:
      T.ty.cat.eq(x, y)
    case x y:
      False{}

def cv.pill(+sel: Maybe<&2, T.ty.Cat>, +m: Maybe<&2, T.ty.Cat>, +tag: String, +label: String) -> W.Html:
  M.cm.btn(cv.if(String, cv.same.cat(sel, m), u => "pill on", u => "pill"), tag, [cv.t(label)])

def cv.pills(+sel: Maybe<&2, T.ty.Cat>, cs: List<&2, T.ty.Cat>) -> List<&2, W.Html>:
  match cs:
    case Nil{}:
      []
    case Con{+c, rest}:
      cv.pill(sel, Some{c}, "pill:" ++ T.ty.cat.name(c), T.ty.cat.label(c)) <> cv.pills(sel, rest)

def cv.tienda(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion",
     [cv.eyebrow("Catálogo completo"), cv.title("h1", "Tienda"),
      M.cm.el("div", "controls",
        [W.el("input", [W.cls("search"), W.Prop{"placeholder", "Buscar por nombre, marca o SKU…"}, W.Prop{"aria-label", "Buscar producto"},
           W.Prop{"value", S.cs.search(s)}, W.On{"input", "search"}], []),
         M.cm.el("div", "pills", cv.pill(S.cs.cat(s), None{}, "pill:", "Todas") <> cv.pills(S.cs.cat(s), T.ty.cats()))]),
      cv.grid(cv.visible(S.cs.products(s), S.cs.search(s), S.cs.cat(s)), "No hay productos que coincidan. Llámanos: seguro lo tenemos en el mostrador.")])]

# A product's page (producto)
# ---------------------------

def cv.slug.of(p: T.ty.Product) -> String:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      slug

def cv.find.at(hit: Bool, p: T.ty.Product, more: Unit -> Maybe<&2, T.ty.Product>) -> Maybe<&2, T.ty.Product>:
  match hit:
    case True{}:
      Some{p}
    case False{}:
      more(Unit{})

def cv.find(ps: List<&2, T.ty.Product>, +slug: String) -> Maybe<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      None{}
    case Con{+p, rest}:
      cv.find.at(String.eq(cv.slug.of(p), slug), p, u => cv.find(rest, slug))

def cv.id.of(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      id

def cv.others.at(keep: Bool, p: T.ty.Product, rest: List<&2, T.ty.Product>) -> List<&2, T.ty.Product>:
  match keep:
    case True{}:
      p <> rest
    case False{}:
      rest

# the category's products but this one
def cv.others(ps: List<&2, T.ty.Product>, +c: T.ty.Cat, +id: Nat) -> List<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      cv.others.at(T.ty.cat.eq(cv.product.cat(p), c) && Bool.not(Nat.is_eq(cv.id.of(p), id)), p, cv.others(rest, c, id))

def cv.related(ps: List<&2, T.ty.Product>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      []
    case Con{p, rest}:
      [M.cm.el("p", "eyebrow relacionados", [cv.t("También te puede servir")]), M.cm.el("div", "grid", cv.cards(Con{p, rest}))]

def cv.stock.page(+n: Nat) -> String:
  cv.if(String, Nat.is_gt(n, 0n), u => "En existencia: " ++ Nat.show(n) ++ " piezas", u => "Agotado — llámanos para apartar la siguiente entrega")

def cv.producto.of(+s: S.cs.S, p: T.ty.Product) -> List<&2, W.Html>:
  match p:
    case T.ty.Product{+id, +sku, slug, +name, +cat, brand, +price, +stock, weight, image, active}:
      [M.cm.el("section", "seccion",
         List.append(&2, W.Html,
           [M.cm.el("p", "eyebrow migas",
              [W.el("a", [W.cls("miga"), W.On{"click", cv.nav(K.ck.VTienda{None{}})}], [cv.t("Tienda")]),
               cv.t(" / "),
               W.el("a", [W.cls("miga"), W.On{"click", cv.nav(K.ck.VTienda{Some{cat}})}], [cv.t(T.ty.cat.label(cat))]),
               cv.t(" / " ++ sku)]),
            M.cm.el("div", "producto",
              [M.cm.el("div", "producto-foto", [cv.photo(image, name, "Fotografía disponible en mostrador", False{})]),
               M.cm.el("div", "producto-info",
                 [M.cm.el("h1", "display producto-titulo", [cv.t(name)]),
                  M.cm.el("p", "muted", [cv.t(cv.brand(brand))]),
                  M.cm.el("p", "producto-precio pr-mono", [cv.t(M.cm.mxn(price))]),
                  M.cm.el("p", "st", [cv.t(cv.stock.page(stock))]),
                  M.cm.el("div", "cantidad",
                    [M.cm.btn("qtybtn", "qty-", [cv.t("−")]),
                     M.cm.el("span", "mono qty-n", [cv.t(Nat.show(S.cs.qty(s)))]),
                     M.cm.btn("qtybtn", "qty+", [cv.t("+")])]),
                  W.el("button", List.append(&2, W.Attr, [W.cls("cta")], List.append(&2, W.Attr, M.cm.disabled(Nat.is_eq(stock, 0n)), [W.On{"click", "addq:" ++ Nat.show(id)}])),
                    [cv.t("Agregar al carrito")])])])],
           cv.related(List.take(&2, T.ty.Product, cv.others(S.cs.products(s), cat, id), 4n))))]

def cv.producto(+s: S.cs.S, m: Maybe<&2, T.ty.Product>) -> List<&2, W.Html>:
  match m:
    case None{}:
      [M.cm.el("section", "seccion", [M.cm.el("p", "muted", [cv.t("Producto no encontrado.")])])]
    case Some{p}:
      cv.producto.of(s, p)

# Contacto
# --------

def cv.addr.lines(xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{x, rest}:
      W.el("br", [], []) <> (cv.t(x) <> cv.addr.lines(rest))

def cv.hours(xs: List<&2, T.ty.Hours>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{T.ty.Hours{d, h}, rest}:
      W.el("tr", [], [W.el("td", [], [cv.t(d)]), M.cm.el("td", "mono", [cv.t(h)])]) <> cv.hours(rest)

# ctaAttrs: the primary button, disabled while its form is not valid or a
# request is out
def cv.cta(ok: Bool, busy: Bool) -> List<&2, W.Attr>:
  W.cls("cta") <> M.cm.disabled(Bool.not(ok) || busy)

def cv.contact.ok(+s: S.cs.S) -> Bool:
  M.cm.filled(S.cs.cName(s)) && M.cm.filled(S.cs.cEmail(s)) && M.cm.filled(S.cs.cMsg(s))

def cv.contacto(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion",
     [cv.eyebrow("Contacto"), cv.title("h1", "¿Buscas refacciones para electrodomésticos? ¡Contáctanos!"),
      M.cm.el("div", "contacto-cols",
        [M.cm.el("div", "panel",
           [M.cm.field("Nombre", [], S.cs.cName(s), "f:cName"),
            M.cm.field("Email", [W.Prop{"type", "email"}], S.cs.cEmail(s), "f:cEmail"),
            M.cm.field("Teléfono", [W.Prop{"type", "tel"}], S.cs.cPhone(s), "f:cPhone"),
            M.cm.el("div", "field", [W.el("label", [], [cv.t("Mensaje")]),
              W.el("textarea", [W.Prop{"value", S.cs.cMsg(s)}, W.On{"input", "f:cMsg"}], [])]),
            W.el("button", List.append(&2, W.Attr, cv.cta(cv.contact.ok(s), S.cs.cBusy(s)), [W.On{"click", "contact"}]), [cv.t("Enviar mensaje")]),
            W.el("p", [W.Prop{"class", S.cs.cNoteCls(s)}], [cv.t(S.cs.cNote(s))])]),
         M.cm.el("div", "panel contacto-info",
           [cv.eyebrow("El mostrador"),
            W.el("p", [], W.el("strong", [], [cv.t(T.ty.store.name())]) <> cv.addr.lines(T.ty.store.address())),
            W.el("a", [W.cls("cta contorno mapa"), W.Prop{"href", T.ty.store.map()}, W.Prop{"target", "_blank"}, W.Prop{"rel", "noopener"}], [cv.t("Cómo llegar")]),
            M.cm.el("table", "horario", [W.el("tbody", [], cv.hours(T.ty.store.hours()))]),
            W.el("p", [],
              [W.el("a", [W.Prop{"href", cv.tel()}, W.cls("mono")], [cv.t(T.ty.store.phone())]),
               W.el("br", [], []),
               W.el("a", [W.Prop{"href", "mailto:" ++ T.ty.store.email()}], [cv.t(T.ty.store.email())])])])])])]

# The cart (carrito)
# ------------------

type cv.Line is Data:
  cv.Line{+p: T.ty.Product, +q: Nat}

def cv.lines.at(m: Maybe<&2, Nat>, p: T.ty.Product, rest: List<&2, cv.Line>) -> List<&2, cv.Line>:
  match m:
    case None{}:
      rest
    case Some{q}:
      cv.Line{p, q} <> rest

# cartLines: the products in the cart, in the products' order, with their
# quantities
def cv.lines(ps: List<&2, T.ty.Product>, +cart: List<&2, K.ck.Ln>) -> List<&2, cv.Line>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      cv.lines.at(N.cn.lookup(cart, cv.id.of(p)), p, cv.lines(rest, cart))

def cv.price.of(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      price

def cv.total(ls: List<&2, cv.Line>) -> Nat:
  match ls:
    case Nil{}:
      0n
    case Con{cv.Line{p, q}, rest}:
      Nat.add(Nat.mul(cv.price.of(p), q), cv.total(rest))

def cv.row(l: cv.Line) -> W.Html:
  match l:
    case cv.Line{T.ty.Product{+id, sku, slug, name, cat, brand, +price, +stock, weight, image, active}, +q}:
      W.el("tr", [],
        [W.el("td", [], [cv.t(name)]),
         M.cm.el("td", "mono", [cv.t(M.cm.mxn(price))]),
         W.el("td", [],
           [M.cm.btn("qtybtn", "set:" ++ Nat.show(id) ++ ":" ++ Nat.show(Nat.sub(q, 1n)), [cv.t("−")]),
            M.cm.el("span", "mono", [cv.t("  " ++ Nat.show(q) ++ "  ")]),
            M.cm.btn("qtybtn", "set:" ++ Nat.show(id) ++ ":" ++ Nat.show(Nat.min(stock, Nat.add(q, 1n))), [cv.t("+")])]),
         M.cm.el("td", "mono", [cv.t(M.cm.mxn(Nat.mul(price, q)))]),
         W.el("td", [], [M.cm.btn("danger", "rm:" ++ Nat.show(id), [cv.t("Quitar")])])])

def cv.rows(ls: List<&2, cv.Line>) -> List<&2, W.Html>:
  match ls:
    case Nil{}:
      []
    case Con{l, rest}:
      cv.row(l) <> cv.rows(rest)

def cv.body.rows(ls: List<&2, cv.Line>) -> List<&2, W.Html>:
  match ls:
    case Nil{}:
      [M.cm.empty.row("5", "Tu carrito está vacío. Todo el catálogo te espera en la tienda.")]
    case Con{l, rest}:
      cv.rows(Con{l, rest})

def cv.carrito(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion",
     [cv.eyebrow("Tu pedido"), cv.title("h1", "Carrito"),
      W.el("table", [], [M.cm.head(["Producto", "Precio", "Cantidad", "Subtotal", ""]),
        W.el("tbody", [], cv.body.rows(cv.lines(S.cs.products(s), S.cs.cart(s))))]),
      M.cm.el("div", "total", [cv.t("Total: "), W.el("b", [], [cv.t(M.cm.mxn(cv.total(cv.lines(S.cs.products(s), S.cs.cart(s)))))])]),
      M.cm.btn("cta", "tocheckout", [cv.t("Proceder al pago")])])]

# Checkout
# --------

# the provider the order goes with: when there is a choice, the one picked
# (the first until one is); else none (the backend picks)
def cv.chosen.at(two: Bool, +pick: Maybe<&2, String>, +pays: List<&2, String>) -> Maybe<&2, String>:
  cv.if(Maybe<&2, String>, two, u => Maybe.or(&2, String, pick, List.head(&2, String, pays)), u => None{})

def cv.chosen(+s: S.cs.S) -> Maybe<&2, String>:
  cv.chosen.at(Nat.is_ge(List.length(&2, String, S.cs.pays(s)), 2n), S.cs.pick(s), S.cs.pays(s))

def cv.co.ok(+s: S.cs.S) -> Bool:
  M.cm.filled(S.cs.oName(s)) && M.cm.filled(S.cs.oEmail(s)) && M.cm.filled(S.cs.oPhone(s)) && M.cm.filled(S.cs.oCalle(s))
    && M.cm.filled(S.cs.oNum(s)) && M.cm.filled(S.cs.oCol(s)) && M.cm.filled(S.cs.oCp(s)) && M.cm.filled(S.cs.oCiu(s))
    && M.cm.filled(S.cs.oEst(s)) && Bool.not(List.is_empty(&2, K.ck.Ln, S.cs.cart(s)))

type cv.Two is Data:
  cv.Two{+a: String, +b: String}

def cv.metodo.words(+p: String) -> cv.Two:
  cv.if(cv.Two, String.eq(p, "stripe"), u => cv.Two{"Tarjeta, Apple Pay o Google Pay", "Procesado por Stripe"},
    u => cv.if(cv.Two, String.eq(p, "mercadopago"), v => cv.Two{"Mercado Pago", "Tarjetas, OXXO, SPEI y meses sin intereses"}, v => cv.Two{p, ""}))

def cv.metodo.at(+p: String, on: Bool, w: cv.Two) -> W.Html:
  match w:
    case cv.Two{titulo, sub}:
      W.el("button", [W.Prop{"type", "button"}, W.cls(cv.if(String, on, u => "metodo on", u => "metodo")), W.On{"click", "pick:" ++ p}],
        [M.cm.el("span", "metodo-titulo", [cv.t(titulo)]), M.cm.el("span", "metodo-sub", [cv.t(sub)])])

def cv.metodos(+sel: String, ps: List<&2, String>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      cv.metodo.at(p, String.eq(sel, p), cv.metodo.words(p)) <> cv.metodos(sel, rest)

def cv.chooser(m: Maybe<&2, String>, +pays: List<&2, String>) -> List<&2, W.Html>:
  match m:
    case None{}:
      []
    case Some{+sel}:
      [M.cm.el("div", "field", [W.el("label", [], [cv.t("Método de pago")])]), M.cm.el("div", "metodos", cv.metodos(sel, pays))]

def cv.checkout(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion",
     [cv.eyebrow("Último paso"), cv.title("h1", "Datos de envío"),
      M.cm.el("p", "muted", [cv.t("Enviamos a todo México por DHL desde Querétaro.")]),
      M.cm.el("div", "panel",
        List.append(&2, W.Html,
          [M.cm.el("div", "formgrid",
             [M.cm.field("Nombre completo *", [], S.cs.oName(s), "f:oName"),
              M.cm.field("Correo electrónico *", [W.Prop{"type", "email"}], S.cs.oEmail(s), "f:oEmail"),
              M.cm.field("Teléfono *", [W.Prop{"type", "tel"}], S.cs.oPhone(s), "f:oPhone")]),
           M.cm.el("div", "formgrid",
             [M.cm.field("Calle *", [], S.cs.oCalle(s), "f:oCalle"), M.cm.field("Número *", [], S.cs.oNum(s), "f:oNum"),
              M.cm.field("Colonia *", [], S.cs.oCol(s), "f:oCol"), M.cm.field("Código postal *", [], S.cs.oCp(s), "f:oCp")]),
           M.cm.el("div", "formgrid",
             [M.cm.field("Ciudad *", [], S.cs.oCiu(s), "f:oCiu"), M.cm.field("Estado *", [], S.cs.oEst(s), "f:oEst"),
              M.cm.field("Referencias (opcional)", [], S.cs.oRef(s), "f:oRef")])],
          cv.chooser(cv.chosen(s), S.cs.pays(s)))),
      W.el("button", List.append(&2, W.Attr, cv.cta(cv.co.ok(s), S.cs.oBusy(s)), [W.On{"click", "pay"}]), [cv.t("Continuar al pago")]),
      M.cm.el("p", "error", [cv.t(S.cs.oErr(s))])])]

# Confirmación (no payment online)
# --------------------------------

def cv.confirmacion(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion", [M.cm.el("div", "panel",
     [M.cm.el("h2", "h2", [cv.t("¡Pedido registrado!")]),
      W.el("p", [], [cv.t("Tu número de pedido es "), M.cm.el("strong", "mono", [cv.t(S.cs.conf(s))]), cv.t(".")]),
      M.cm.el("p", "muted", [cv.t("El pago en línea no está disponible en este entorno. Nos pondremos en contacto contigo para coordinar el pago y el envío.")]),
      M.cm.btn("cta", cv.nav(K.ck.VTienda{None{}}), [cv.t("Volver a la tienda")])])])]

# Cuenta (social sign-in, and one's orders)
# ----------------------------------------

def cv.provider.label(+p: String) -> String:
  cv.if(String, String.eq(p, "google"), u => "Google", u => cv.if(String, String.eq(p, "facebook"), v => "Facebook", v => p))

def cv.provider.btns(ps: List<&2, String>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      []
    case Con{+p, rest}:
      M.cm.btn("cta", "login:" ++ p, [cv.t("Continuar con " ++ cv.provider.label(p))]) <> cv.provider.btns(rest)

def cv.login.panel(ps: List<&2, String>) -> List<&2, W.Html>:
  match ps:
    case Nil{}:
      [M.cm.el("h2", "h2", [cv.t("Iniciar sesión")]),
       M.cm.el("p", "muted", [cv.t("El inicio de sesión no está disponible en este entorno (sin credenciales de proveedor).")])]
    case Con{p, rest}:
      [M.cm.el("h2", "h2", [cv.t("Iniciar sesión")]),
       M.cm.el("p", "muted", [cv.t("Inicia sesión para guardar tus datos y consultar tus pedidos.")]),
       M.cm.el("div", "rowbtns", cv.provider.btns(Con{p, rest}))]

def cv.waybill(m: Maybe<&2, String>) -> String:
  Maybe.default(&2, String, m, "—")

def cv.mine.row(o: T.ty.Summary) -> W.Html:
  match o:
    case T.ty.Summary{id, ref, st, customer, total, waybill, created}:
      W.el("tr", [],
        [M.cm.el("td", "mono", [W.el("strong", [], [cv.t(ref)])]),
         W.el("td", [], [cv.t(M.cm.day(created))]),
         M.cm.el("td", "mono", [cv.t(M.cm.mxn(total))]),
         W.el("td", [], [M.cm.badge(st)]),
         M.cm.el("td", "mono", [cv.t(cv.waybill(waybill))])])

def cv.mine.rows(os: List<&2, T.ty.Summary>) -> List<&2, W.Html>:
  match os:
    case Nil{}:
      []
    case Con{o, rest}:
      cv.mine.row(o) <> cv.mine.rows(rest)

def cv.mine(os: List<&2, T.ty.Summary>) -> List<&2, W.Html>:
  match os:
    case Nil{}:
      [M.cm.empty.row("5", "Aún no tienes pedidos.")]
    case Con{o, rest}:
      cv.mine.rows(Con{o, rest})

def cv.cuenta.of(+s: S.cs.S, m: Maybe<&2, T.ty.User>) -> W.Html:
  match m:
    case None{}:
      M.cm.el("div", "panel", cv.login.panel(S.cs.auths(s)))
    case Some{T.ty.User{n, e}}:
      M.cm.el("div", "panel",
        [M.cm.el("h2", "h2", [cv.t("Hola, " ++ n)]),
         M.cm.el("p", "muted", [cv.t(e)]),
         M.cm.el("div", "rowbtns", [M.cm.button("logout", [cv.t("Cerrar sesión")])]),
         M.cm.el("h2", "h2", [cv.t("Mis pedidos")]),
         W.el("table", [], [M.cm.head(["Pedido", "Fecha", "Total", "Estado", "Guía DHL"]), W.el("tbody", [], cv.mine(S.cs.mine(s)))])])

def cv.cuenta(+s: S.cs.S) -> List<&2, W.Html>:
  [M.cm.el("section", "seccion", [cv.cuenta.of(s, S.cs.user(s))])]

# Pago (back from a hosted checkout)
# ----------------------------------

def cv.pago.title(+k: String) -> String:
  cv.if(String, String.eq(k, "exito"), u => "¡Gracias por tu compra!",
    u => cv.if(String, String.eq(k, "pendiente"), v => "Pago en proceso", v => "El pago no se completó"))

def cv.pago.note(+k: String) -> String:
  cv.if(String, String.eq(k, "exito"), u => "Recibirás la confirmación del envío por correo.",
    u => "Si el pago no se concreta, puedes intentarlo de nuevo desde la tienda.")

def cv.st.word(m: Maybe<&2, T.ty.St>) -> String:
  match m:
    case None{}:
      "consultando…"
    case Some{st}:
      T.ty.st.label(st)

def cv.pago.of(+s: S.cs.S, v: K.ck.V) -> List<&2, W.Html>:
  match v:
    case K.ck.VPago{+k, ref}:
      [M.cm.el("section", "seccion",
         [M.cm.el("div", "panel",
            [M.cm.el("h2", "h2", [cv.t(cv.pago.title(k))]),
             W.el("p", [], [cv.t("Pedido "), M.cm.el("strong", "mono", [cv.t(ref)])]),
             W.el("p", [], [cv.t("Estado actual: "), W.el("strong", [], [cv.t(cv.st.word(S.cs.status(s)))])]),
             M.cm.el("p", "muted", [cv.t(cv.pago.note(k))])]),
          M.cm.btn("cta", cv.nav(K.ck.VTienda{None{}}), [cv.t("Volver a la tienda")])])]
    case x:
      []

# The footer
# ----------

def cv.br.lines(xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{x, Nil{}}:
      [cv.t(x)]
    case Con{x, rest}:
      cv.t(x) <> (W.el("br", [], []) <> cv.br.lines(rest))

# T.justifyLeft n ' ' s
def cv.pad(+n: Nat, +s: String) -> String:
  s ++ String.repeat(" ", Nat.sub(n, String.length(s)))

def cv.hour.lines(xs: List<&2, T.ty.Hours>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      []
    case Con{T.ty.Hours{d, h}, rest}:
      cv.t(cv.pad(11n, d) ++ h) <> (W.el("br", [], []) <> cv.hour.lines(rest))

def cv.footer() -> W.Html:
  M.cm.el("footer", "pie", [M.cm.el("div", "pie-in",
    [M.cm.el("div", "pie-col",
       [M.cm.el("p", "display pie-marca", [cv.t("Directo")]),
        M.cm.el("p", "pie-txt", [cv.t("Refacciones para electrodomésticos originales, al mejor precio de Querétaro desde hace más de 43 años.")])]),
     M.cm.el("div", "pie-col",
       [M.cm.el("p", "eyebrow claro", [cv.t("El mostrador")]),
        M.cm.el("p", "pie-txt", cv.br.lines(T.ty.store.address())),
        W.el("a", [W.cls("pie-link"), W.Prop{"href", T.ty.store.map()}, W.Prop{"target", "_blank"}, W.Prop{"rel", "noopener"}], [cv.t("Cómo llegar")])]),
     M.cm.el("div", "pie-col",
       [M.cm.el("p", "eyebrow claro", [cv.t("Horario")]),
        M.cm.el("p", "pie-txt mono", cv.hour.lines(T.ty.store.hours()))]),
     M.cm.el("div", "pie-col",
       [M.cm.el("p", "eyebrow claro", [cv.t("Contacto")]),
        W.el("a", [W.cls("pie-link mono"), W.Prop{"href", cv.tel()}], [cv.t(T.ty.store.phone())]),
        W.el("br", [], []),
        W.el("a", [W.cls("pie-link"), W.Prop{"href", "mailto:" ++ T.ty.store.email()}], [cv.t(T.ty.store.email())]),
        W.el("br", [], []),
        W.el("a", [W.cls("pie-link"), W.On{"click", cv.nav(K.ck.VContacto{})}], [cv.t("Escríbenos")])])])])

# The page
# --------

def cv.body(+s: S.cs.S, v: K.ck.V) -> List<&2, W.Html>:
  match v:
    case K.ck.VInicio{}:
      cv.inicio(s)
    case K.ck.VInfo{+slug}:
      cv.info.page(s, N.cn.info(slug))
    case K.ck.VTienda{c}:
      cv.tienda(s)
    case K.ck.VProducto{+slug}:
      cv.producto(s, cv.find(S.cs.products(s), slug))
    case K.ck.VContacto{}:
      cv.contacto(s)
    case K.ck.VCarrito{}:
      cv.carrito(s)
    case K.ck.VCheckout{}:
      cv.checkout(s)
    case K.ck.VConfirmacion{}:
      cv.confirmacion(s)
    case K.ck.VCuenta{}:
      cv.cuenta(s)
    case K.ck.VPago{k, r}:
      cv.pago.of(s, S.cs.start(s))

def cv.view(+s: S.cs.S) -> W.Html:
  W.el("div", [], [cv.header(s), M.cm.el("div", "vista", cv.body(s, S.cs.view(s))), cv.footer()])
