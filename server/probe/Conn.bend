import Base
import ../Conn.bend as Cn

# Conn on sample URLs: each, then its bare URL and its passfile line.

def line(m: Maybe<&2, String>) -> String:
  match m:
    case None{}:
      "(no line)"
    case Some{l}:
      String.trim(l)

def one(+u: String) -> String:
  u ++ "\n  bare: " ++ Cn.cn.bare(u) ++ "\n  line: " ++ line(Cn.cn.line(u))

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(one("postgres://directo@127.0.0.1:5491/directo"))
    IO.print(one("postgres://directo:s3cret@localhost:5432/directo"))
    IO.print(one("postgresql://us%3Aer:p%40ss%3Aw%5Cd%25@db.example:5432/directo?sslmode=require"))
    IO.print(one("postgres://directo:pa@ss@localhost/directo"))
    IO.print(one("postgres://directo:%zz%4@localhost/directo"))
    IO.print(one("postgres://directo:clave%C3%B1@h"))
    IO.print(one("postgres://:onlypw@h/db"))
    IO.print(one("postgres://localhost/directo"))
    IO.print(one("host=localhost dbname=directo password=x"))
