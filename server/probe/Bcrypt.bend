import Base
import ../Auth.bend as Au
import ../../../bend-bcrypt/Bcrypt.bend as Bc

# bend-bcrypt on the development hash (bcrypt of "directo", $2y$, cost 12):
# the right password checks, a wrong one does not.

def word(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print("directo: " ++ word(Bc.bc.check(Au.au.pw.bytes("directo"), Au.au.dev.hash())))
    IO.print("Directo: " ++ word(Bc.bc.check(Au.au.pw.bytes("Directo"), Au.au.dev.hash())))
