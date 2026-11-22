import Base
import ../Req.bend as Q
import ../../shared/Types.bend as T
import ../../shared/Int.bend as I
import ../../../bend-wire/Wire.bend as W

# Req.bend on bodies whose answers from the Haskell backend (aeson's words,
# servant's 400) were seen: each line "ok" or "BAD".

def pr.line(+name: String, +got: String, +want: String) -> String:
  Bool.pick(String, String.eq(got, want), "ok  ", "BAD ") ++ name ++ ": " ++ got

def pr.r(-X: Data, r: Result<&2, &2, String, X>) -> String:
  match r:
    case Fail{m}:
      m
    case Done{x}:
      "read"

def pr.items(xs: List<&2, T.ty.Item>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{T.ty.Item{p, q}, rest}:
      "(" ++ I.in.show(p) ++ " x" ++ I.in.show(q) ++ ")" ++ pr.items(rest)

def pr.co(r: Result<&2, &2, String, T.ty.Checkout>) -> String:
  match r:
    case Fail{m}:
      m
    case Done{T.ty.Checkout{n, e, p, a, items, pr}}:
      n ++ " " ++ pr.items(items)

def pr.body(+q: String) -> String:
  "{\"customerName\":\"a\",\"customerEmail\":\"b\",\"customerPhone\":\"c\",\"address\":{\"calle\":\"\",\"numero\":\"\",\"colonia\":\"\",\"codigoPostal\":\"\",\"ciudad\":\"\",\"estado\":\"\",\"referencias\":null},\"items\":[{\"ciProductId\":1,\"ciQuantity\":" ++ q ++ "}],\"paymentProvider\":null}"

def pr.q(+q: String, +want: String) -> String:
  pr.line("qty " ++ q, pr.co(Q.rq.checkout(W.wr.utf8.of(pr.body(q)))), want)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(pr.line("missing", pr.co(Q.rq.checkout(W.wr.utf8.of("{\"customerName\":\"x\"}"))),
      "Error in $: parsing Directo.Types.CheckoutReq(CheckoutReq) failed, key \"customerEmail\" not found"))
    IO.print(pr.line("{nope", pr.co(Q.rq.checkout(W.wr.utf8.of("{nope"))), "Unexpected \"nope\", expecting record key literal or }"))
    IO.print(pr.line("contact []", pr.r(T.ty.Contact, Q.rq.contact(W.wr.utf8.of("[]"))),
      "Error in $: parsing Directo.Types.ContactReq(ContactReq) failed, expected Object, but encountered Array"))
    IO.print(pr.line("contact no msg", pr.r(T.ty.Contact, Q.rq.contact(W.wr.utf8.of("{\"crName\":\"Ana\",\"crEmail\":\"a@b.c\",\"crPhone\":\"1\"}"))),
      "Error in $: parsing Directo.Types.ContactReq(ContactReq) failed, key \"crMessage\" not found"))
    IO.print(pr.line("login 1", pr.r(String, Q.rq.login(W.wr.utf8.of("{\"lrPassword\":1}"))),
      "Error in $.lrPassword: parsing Text failed, expected String, but encountered Number"))
    IO.print(pr.line("login {}", pr.r(String, Q.rq.login(W.wr.utf8.of("{}"))),
      "Error in $: parsing Directo.Types.LoginRequest(LoginRequest) failed, key \"lrPassword\" not found"))
    IO.print(pr.q("1e30", "Error in $.items[0].ciQuantity: parsing Int failed, value is either floating or will cause over or underflow 1.0e30"))
    IO.print(pr.q("1.5", "Error in $.items[0].ciQuantity: parsing Int failed, value is either floating or will cause over or underflow 1.5"))
    IO.print(pr.q("99999999999999999999", "Error in $.items[0].ciQuantity: parsing Int failed, value is either floating or will cause over or underflow 9.9999999999999999999e19"))
    IO.print(pr.q("\"1\"", "Error in $.items[0].ciQuantity: parsing Int failed, expected Number, but encountered String"))
    IO.print(pr.q("2.0", "a (1 x2)"))
    IO.print(pr.q("1e2", "a (1 x100)"))
    IO.print(pr.q("-1", "a (1 x-1)"))
    IO.print(pr.line("ok", pr.co(Q.rq.checkout(W.wr.utf8.of(" " ++ pr.body("3") ++ " \n"))), "a (1 x3)"))
    IO.print(pr.line("trailing", pr.co(Q.rq.checkout(W.wr.utf8.of(pr.body("3") ++ " x"))), "Trailing garbage"))
