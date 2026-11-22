import Base
import ../Common.bend as M
import ../ClientView.bend as V
import ../../shared/Types.bend as T

# The store's search on a catalog as the backend answers it (the file
# named by PRODUCTS): how many products each search keeps.

def count(ps: List<&2, T.ty.Product>) -> String:
  Nat.show(List.length(&2, T.ty.Product, ps))

def got(r: File & Result<&1, &1, U32 & String, String>) -> IO(String):
  match r:
    case (f, Done{s}):
      do IO<String>:
        File.close(f)
        return s
    case (f, Fail{e}):
      do IO<String>:
        File.close(f)
        return ""

def opened(r: Result<&1, &1, U32 & String, File>) -> IO(String):
  match r:
    case Fail{e}:
      IO.pure(String, "")
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, String>, String, File.read(f, 16777216), x => got(x))

def main() -> IO(Unit):
  do IO<Unit>:
    path : String <- IO.try(String, IO.get_env("PRODUCTS"))
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "r")
    +body : String <- opened(r)
    +ps : List<&2, T.ty.Product> = M.cm.products(body)
    IO.print("all: " ++ count(ps))
    IO.print("lower: " ++ M.cm.lower("  ACTU ") ++ "|" ++ String.trim("  ACTU ") ++ "|")
    IO.print("actu: " ++ count(V.cv.visible(ps, "  ACTU ", None{})))
    IO.print("whirlpool: " ++ count(V.cv.visible(ps, "whirlpool", None{})))
    IO.print("zzz: " ++ count(V.cv.visible(ps, "zzzzqqq", None{})))
