import Base
import ../Int.bend as I

# Int.bend on examples: a path piece read as servant reads an Int capture
# (the wanted texts are the Haskell backend's answers to the same pieces),
# and Int's comparisons. Each line "ok" or "BAD".

def pr.line(+name: String, +got: String, +want: String) -> String:
  Bool.pick(String, String.eq(got, want), "ok  ", "BAD ") ++ name ++ ": " ++ got

def pr.read(r: Result<&2, &2, String, I.in.I>) -> String:
  match r:
    case Done{i}:
      "= " ++ I.in.show(i)
    case Fail{e}:
      e

def pr.r(+s: String, +want: String) -> String:
  pr.line("read [" ++ s ++ "]", pr.read(I.in.read(s)), want)

def pr.b(b: Bool) -> String:
  Bool.pick(String, b, "True", "False")

def pr.m(m: Maybe<&2, Nat>) -> String:
  match m:
    case None{}:
      "None"
    case Some{n}:
      Nat.show(n)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(pr.r("abc", "could not parse: `abc' (input does not start with a digit)"))
    IO.print(pr.r("5x", "could not parse: `5x'"))
    IO.print(pr.r("+5", "= 5"))
    IO.print(pr.r("05", "= 5"))
    IO.print(pr.r("-", "could not parse: `-' (input does not start with a digit)"))
    IO.print(pr.r("1.0", "could not parse: `1.0'"))
    IO.print(pr.r(" 5", "could not parse: ` 5' (input does not start with a digit)"))
    IO.print(pr.r("-0", "= 0"))
    IO.print(pr.r("-000", "= 0"))
    IO.print(pr.r("+", "could not parse: `+' (input does not start with a digit)"))
    IO.print(pr.r("+-5", "could not parse: `+-5' (input does not start with a digit)"))
    IO.print(pr.r("0x5", "could not parse: `0x5'"))
    IO.print(pr.r("", "could not parse: `' (input does not start with a digit)"))
    IO.print(pr.r("-17", "= -17"))
    IO.print(pr.r("9223372036854775807", "= 9223372036854775807"))
    IO.print(pr.r("9223372036854775808", "out of bounds: `9223372036854775808' (should be between -9223372036854775808 and 9223372036854775807)"))
    IO.print(pr.r("-9223372036854775808", "= -9223372036854775808"))
    IO.print(pr.r("-9223372036854775809", "out of bounds: `-9223372036854775809' (should be between -9223372036854775808 and 9223372036854775807)"))
    IO.print(pr.r("99999999999999999999", "out of bounds: `99999999999999999999' (should be between -9223372036854775808 and 9223372036854775807)"))
    IO.print(pr.r("00000000000000000000009", "= 9"))
    IO.print(pr.line("nat 42", pr.m(I.in.nat(I.in.mk(False{}, "0042"))), "42"))
    IO.print(pr.line("nat 10^14-1", pr.m(I.in.nat(I.in.mk(False{}, "99999999999999"))), "99999999999999"))
    IO.print(pr.line("nat 10^14", pr.m(I.in.nat(I.in.mk(False{}, "100000000000000"))), "None"))
    IO.print(pr.line("nat -3", pr.m(I.in.nat(I.in.mk(True{}, "3"))), "None"))
    IO.print(pr.line("-3 <= 0", pr.b(I.in.le.nat(I.in.mk(True{}, "3"), 0n)), "True"))
    IO.print(pr.line("7 <= 7", pr.b(I.in.le.nat(I.in.mk(False{}, "7"), 7n)), "True"))
    IO.print(pr.line("8 <= 7", pr.b(I.in.le.nat(I.in.mk(False{}, "8"), 7n)), "False"))
    IO.print(pr.line("10^18 <= 7", pr.b(I.in.le.nat(I.in.mk(False{}, "1000000000000000000"), 7n)), "False"))
