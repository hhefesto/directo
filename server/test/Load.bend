import Base

# directo-load: the rehearsal's traffic (flake check `rehearsal`).
#
#   directo-load URL MS COUNT
#
# GETs URL COUNT times, one after the other, MS milliseconds apart, and
# prints a line for each: its HTTP status ("000" when nothing answered in 10
# s; "curl did not run: ..." when curl could not start). The rehearsal
# counts the lines that are not 200. curl makes each request (Base has no
# HTTP client); the package puts it in PATH.

def code.of(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> String:
  match r:
    case Done{(c, (out, err))}:
      String.trim(out)
    case Fail{(c, msg)}:
      "curl did not run: " ++ msg

def get(+url: String) -> IO(String):
  do IO<String>:
    r : Result<&1, &1, U32 & String, U32 & (String & String)> <- Process.run("curl", ["-s", "-o", "/dev/null", "-w", "%{http_code}", "-m", "10", url], "", 65536, 20000)
    return code.of(r)

def load(n: Nat, +url: String, +ms: U32) -> IO(Unit):
  match n:
    case 0n:
      IO.pure(Unit, Unit{})
    case 1n+p:
      do IO<Unit>:
        c : String <- get(url)
        IO.print(c)
        IO.sleep(ms)
        load(p, url, ms)

def num(m: Maybe<&2, U32>) -> U32:
  match m:
    case Some{x}:
      x
    case None{}:
      0

def main.args(xs: List<String>) -> IO(Unit):
  match xs:
    case _ <> url <> ms <> count <> Nil{}:
      load(U32.to_nat(num(U32.read(count))), url, num(U32.read(ms)))
    case _:
      IO.die(Unit, 2, "usage: directo-load URL MS COUNT")

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    main.args(argv)
