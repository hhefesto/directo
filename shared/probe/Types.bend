import Base
import ../Types.bend as T

# What Types.bend's formatting gives, beside what Directo.Types gives (worked
# out by GHC on the same inputs, written here): each line "ok" or "BAD".

def pr.line(+name: String, +got: String, +want: String) -> String:
  Bool.pick(String, String.eq(got, want), "ok  ", "BAD ") ++ name ++ ": " ++ got

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(pr.line("mxn 0", T.ty.mxn.text(0n), "$0.00"))
    IO.print(pr.line("mxn 5", T.ty.mxn.text(5n), "$0.05"))
    IO.print(pr.line("mxn 49500", T.ty.mxn.text(49500n), "$495.00"))
    IO.print(pr.line("mxn 123450", T.ty.mxn.text(123450n), "$1,234.50"))
    IO.print(pr.line("mxn 690000", T.ty.mxn.text(690000n), "$6,900.00"))
    IO.print(pr.line("mxn 100000000", T.ty.mxn.text(100000000n), "$1,000,000.00"))
    IO.print(pr.line("mxn 12345678901", T.ty.mxn.text(U32.to_nat(1234567890)), "$12,345,678.90"))
    IO.print(pr.line("label", T.ty.cat.label(T.ty.AiresAcondicionados{}), "Aires Acondicionados"))
    IO.print(pr.line("read label", T.ty.cat.name(Maybe.default(&2, T.ty.Cat, T.ty.cat.read("Motores y Bombas"), T.ty.Otros{})), "MotoresYBombas"))
