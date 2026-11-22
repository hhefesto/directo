import Base
import ../Pg.bend as P
import ../../../bend-json/Json.bend as J

# Pg on a live database (DATABASE_URL): a query with text, NULL and a value
# with a quote in it, read back as JSON; a failing one; rows; times as
# aeson writes them.

def show(r: Result<&2, &2, String, J.js.Json>) -> String:
  match r:
    case Fail{e}:
      "FAIL " ++ e
    case Done{j}:
      "ok " ++ J.js.show(j)

def main() -> IO(Unit):
  do IO<Unit>:
    url : String <- IO.try(String, IO.get_env("DATABASE_URL"))
    +cfg : P.pg.Cfg = P.pg.Cfg{"psql", url}
    a : Result<&2, &2, String, J.js.Json> <- P.pg.one(cfg, P.pg.Q{"SELECT jsonb_build_array($1::text, $2::text, $3::int, $1 || '!')", [Some{"it's; DROP TABLE x --"}, None{}, Some{"42"}]})
    IO.print(show(a))
    b : Result<&2, &2, String, J.js.Json> <- P.pg.one(cfg, P.pg.Q{"SELECT nope", []})
    IO.print(show(b))
    c : Result<&2, &2, String, J.js.Json> <- P.pg.one(cfg, P.pg.Q{"SELECT coalesce(jsonb_agg(jsonb_build_array(id, sku, name, to_char(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS.US'))), '[]') FROM (SELECT * FROM products ORDER BY id LIMIT 2) p", []})
    IO.print(show(c))
    IO.print(P.pg.time("2026-07-09T18:04:05.123400") ++ " " ++ P.pg.time("2026-07-09T18:04:05.000000") ++ " " ++ P.pg.time("2026-07-09T18:04:05.000001"))
