import Base
import ../shared/Types.bend as T

# ClientTypes: what the storefront's state is made of besides the API's
# types: which view is shown (the client's View), and a line of the cart.
#
# Every def is prefixed `ck.` (a program's defs share one namespace).

# The views (client/Main.hs's View)
type ck.V is Data:
  ck.VInicio{}
  # one of the seven category pages, by slug
  ck.VInfo{+slug: String}
  ck.VTienda{+cat: Maybe<&2, T.ty.Cat>}
  # a product, by slug
  ck.VProducto{+slug: String}
  ck.VContacto{}
  ck.VCarrito{}
  ck.VCheckout{}
  ck.VConfirmacion{}
  ck.VCuenta{}
  # back from a hosted checkout: its kind (exito, error, pendiente) and the
  # order's reference
  ck.VPago{+kind: String, +ref: String}

# The cart means a finite map from product ids to quantities (client/
# Main.hs's Cart, a Map Int64 Int), held as its lines in the ids' order.
type ck.Ln is Data:
  ck.Ln{+pid: Nat, +q: Nat}
