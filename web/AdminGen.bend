import Base
import ./Gen.bend as G

# The admin's state (`bend AdminGen.bend > AdminState.bend`): one field for
# each thing admin/Main.hs holds in a Dynamic or a widget holds of its own.
# screen: 0 loading, 1 the login, 2 the panel; tab: 0 Dashboard, 1 Pedidos,
# 2 Productos, 3 Clientes, 4 Mensajes.

def f(+n: String, +t: String, +d: String) -> G.gen.Field:
  G.gen.Field{n, t, d}

def fields() -> List<&2, G.gen.Field>:
  [f("screen", "Nat", "0n"), f("pw", "String", "\"\""), f("loginErr", "String", "\"\""), f("tab", "Nat", "0n"),
   f("dash", "List<&2, T.ty.Summary>", "[]"), f("bD", "K.ak.Board", "K.ak.board()"),
   f("orders", "List<&2, T.ty.Summary>", "[]"), f("filter", "String", "\"todos\""), f("bP", "K.ak.Board", "K.ak.board()"),
   f("products", "List<&2, T.ty.Product>", "[]"), f("edit", "Maybe<&2, T.ty.Product>", "None{}"),
   f("form", "K.ak.Form", "K.ak.Form{\"\", \"\", \"\", \"\", \"Otros\", \"\", \"0\", \"\", \"\", True{}}"), f("pErr", "String", "\"\""),
   f("customers", "List<&2, T.ty.Customer>", "[]"), f("cust", "Maybe<&2, T.ty.Customer>", "None{}"),
   f("history", "List<&2, T.ty.Summary>", "[]"), f("bC", "K.ak.Board", "K.ak.board()"),
   f("messages", "List<&2, T.ty.Message>", "[]")]

def main() -> IO(Unit):
  IO.print(G.gen.module(fields(), ["import Base", "import ../shared/Types.bend as T", "import ./AdminTypes.bend as K"],
    "as.", "as.S", "AdminGen.bend"))
