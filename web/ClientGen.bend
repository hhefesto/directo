import Base
import ./Gen.bend as G

# The storefront's state (`bend ClientGen.bend > ClientState.bend`): one field
# for each thing client/Main.hs holds in a Dynamic, or a widget holds of its
# own (the forms' inputs, the quantity on a product's page).

def f(+n: String, +t: String, +d: String) -> G.gen.Field:
  G.gen.Field{n, t, d}

def fields() -> List<&2, G.gen.Field>:
  [f("view", "K.ck.V", "K.ck.VInicio{}"), f("start", "K.ck.V", "K.ck.VInicio{}"),
   f("products", "List<&2, T.ty.Product>", "[]"), f("user", "Maybe<&2, T.ty.User>", "None{}"),
   f("auths", "List<&2, String>", "[]"), f("pays", "List<&2, String>", "[]"),
   f("cart", "List<&2, K.ck.Ln>", "[]"), f("search", "String", "\"\""),
   f("cat", "Maybe<&2, T.ty.Cat>", "None{}"), f("qty", "Nat", "1n"),
   f("cName", "String", "\"\""), f("cEmail", "String", "\"\""), f("cPhone", "String", "\"\""), f("cMsg", "String", "\"\""),
   f("cBusy", "Bool", "False{}"), f("cNoteCls", "String", "\"\""), f("cNote", "String", "\"\""),
   f("oName", "String", "\"\""), f("oEmail", "String", "\"\""), f("oPhone", "String", "\"\""),
   f("oCalle", "String", "\"\""), f("oNum", "String", "\"\""), f("oCol", "String", "\"\""), f("oCp", "String", "\"\""),
   f("oCiu", "String", "\"\""), f("oEst", "String", "\"\""), f("oRef", "String", "\"\""),
   f("pick", "Maybe<&2, String>", "None{}"), f("oBusy", "Bool", "False{}"), f("oErr", "String", "\"\""),
   f("conf", "String", "\"\""), f("mine", "List<&2, T.ty.Summary>", "[]"), f("status", "Maybe<&2, T.ty.St>", "None{}")]

def main() -> IO(Unit):
  IO.print(G.gen.module(fields(), ["import Base", "import ../shared/Types.bend as T", "import ./ClientTypes.bend as K"],
    "cs.", "cs.S", "ClientGen.bend"))
