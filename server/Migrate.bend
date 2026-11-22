import Base
import ./Md5.bend as M
import ./Conn.bend as Cn
import ../../bend-files/Stat.bend as Fs
import ../../bend-radix/Radix.bend as Rx
import ../../bend-wire/Wire.bend as W
import ../../bend-json/Json.bend as J

# directo-migrate in Bend: backend/app/Migrate.hs, which runs
# postgresql-simple-migration's MigrationInitialization, then
# MigrationDirectory MIGRATIONS_DIR, verbose, in one transaction.
#
# What it means. The database keeps, in `schema_migrations` (filename
# varchar(512), checksum varchar(32), executed_at), the scripts that ran on
# it, each with its checksum: the base 64 of the MD5 of its bytes
# (Md5.bend). The scripts are the directory's files, but those whose name
# starts with ".", sorted by name; each, in that order, is
#
# - Ok, when the table has a row for its name with its checksum: nothing
#   is run;
# - run, when the table has no row for its name: its text runs, then its
#   row is written (the time, the database's now());
# - refused, when the table's row for its name has another checksum: the
#   migration stops there, with "migration error: NAME" (exit 1); what ran
#   before it is kept (withTransaction commits what returns, even an
#   error).
#
# A script that fails (an SQL error) rolls back all of the run, the table's
# creation too (exit 1). What it prints is Migrate.hs's: "Initializing
# schema", a line per script ("Ok:\tNAME", "Execute:\tNAME", "Fail:\tNAME"),
# then "migrations: ok".
#
# The machine. Base has no PostgreSQL client, so psql runs the SQL, as for
# the backend (Pg.bend), in two runs:
#
# 1. a read: in a transaction rolled back, the table made if it is not
#    there and each script's row read (its checksum, or null), as one JSON
#    array;
# 2. the writes, in one transaction (psql's --single-transaction, with
#    ON_ERROR_STOP: an error anywhere rolls all of it back): the table made
#    if it is not there and locked against another migrator, the rows read
#    again and the run stopped if they are not what the read saw (so that
#    the plan made from the read is still the database's), then each
#    script's step, in order.
#
# A script's text goes to psql as an argument (-c), which psql sends to the
# server as it is, one query of many statements, as postgresql-simple's
# execute_ does: psql neither reads its backslash commands nor puts in its
# :variables. Its output is thrown away (\o /dev/null), as execute_'s. Its
# row's insert prints the "Execute:" line, so the lines printed are those of
# the steps that ran, in order, also when a later one fails.
#
# A script that cannot be such an argument is refused before anything runs:
# one that is not UTF-8 (its text would not be its bytes), has a NUL byte
# (an argument ends at it; libpq's PQexec, too, would end the text there),
# or is longer than an argument may be (128 KiB, less its NUL).
#
# Settings, from the environment: DATABASE_URL and MIGRATIONS_DIR (each
# required, as Migrate.hs's requireEnv: "missing env: NAME", exit 1);
# DIRECTO_PSQL (psql's program: psql from PATH); PGPASSFILE (where a
# password in DATABASE_URL goes, not on psql's command line: Conn.bend).
#
# Every def is prefixed `mg.` (a program's defs share one namespace).

# A script: its name, its text, its checksum
type mg.Script is Data:
  mg.Script{name: String, text: String, sum: String}

# What becomes of a script: it ran before with this text, it is to run, or
# it ran with other text (the run stops there)
type mg.Step is Data:
  mg.Ok{name: String}
  mg.Run{s: mg.Script}
  mg.Bad{name: String}

def mg.tab() -> String:
  SCon{Chr{9}, SNil{}}

def mg.backslash() -> String:
  SCon{Chr{92}, SNil{}}

# SQL text
# --------

# text as an SQL literal, E'...': each \ and ' after a \ (an E'' literal
# reads them so whatever standard_conforming_strings says)
def mg.esc(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, t}:
      Bool.pick(String, U32.is_eq(c, 92) || U32.is_eq(c, 39), SCon{Chr{92}, SCon{Chr{c}, SNil{}}}, SCon{Chr{c}, SNil{}}) ++ mg.esc(t)

def mg.lit(s: String) -> String:
  "E'" ++ mg.esc(s) ++ "'"

# Migrate.hs's table (initializeSchema's text)
def mg.create() -> String:
  "create table if not exists schema_migrations ( filename varchar(512) not null, checksum varchar(32) not null, executed_at timestamp without time zone not null default now() );"

def mg.lock() -> String:
  "lock table schema_migrations in share row exclusive mode"

# the names as VALUES rows (i, name), numbered from n
def mg.values(names: List<&2, String>, +n: Nat, sep: String) -> String:
  match names:
    case Nil{}:
      ""
    case Con{x, rest}:
      sep ++ "(" ++ Nat.show(n) ++ ", " ++ mg.lit(x) ++ ")" ++ mg.values(rest, Nat.add(n, 1n), ", ")

# each name's checksum in the table (checkScript's query: the first row for
# it), null when it has none, in the names' order, as one JSON array
def mg.seen.sql(names: List<&2, String>) -> String:
  "select json_agg((select checksum from schema_migrations where filename = v.n limit 1) order by v.i) from (values "
    ++ mg.values(names, 1n, "") ++ ") v(i, n)"

def mg.jlit(j: J.js.Json) -> String:
  match j:
    case J.js.Str{c}:
      mg.lit(c)
    case x:
      "NULL"

def mg.seen.vals(names: List<&2, String>, seen: List<&2, J.js.Json>, sep: String) -> String:
  match names seen:
    case Con{x, ns} Con{j, js}:
      sep ++ "(" ++ mg.lit(x) ++ ", " ++ mg.jlit(j) ++ ")" ++ mg.seen.vals(ns, js, ", ")
    case _ _:
      ""

# The run stopped (an error, so all of it rolled back) if a script's row is
# not what the read saw
def mg.guard(names: List<&2, String>, seen: List<&2, J.js.Json>) -> List<&2, String>:
  match names:
    case Nil{}:
      []
    case Con{x, rest}:
      ["create temp table directo_migrate_seen (n text, c text) on commit drop",
       "insert into directo_migrate_seen values " ++ mg.seen.vals(x <> rest, seen, ""),
       "do $$ begin if exists (select 1 from directo_migrate_seen m where (select checksum from schema_migrations s where s.filename = m.n limit 1) is distinct from m.c) then raise exception 'schema_migrations changed after directo-migrate read it: run it again'; end if; end $$"]

# a step's commands: an Ok line printed; a script run (its output thrown
# away), then its row written, which prints its Execute line
def mg.cmd(st: mg.Step) -> List<&2, String>:
  match st:
    case mg.Ok{name}:
      ["select " ++ mg.lit("Ok:" ++ mg.tab() ++ name)]
    case mg.Run{mg.Script{name, text, sum}}:
      [mg.backslash() ++ "o /dev/null", text, mg.backslash() ++ "o",
       "insert into schema_migrations(filename, checksum) values(" ++ mg.lit(name) ++ ", " ++ mg.lit(sum) ++ ") returning "
         ++ mg.lit("Execute:" ++ mg.tab()) ++ " || filename"]
    case mg.Bad{name}:
      []

def mg.cmds(steps: List<&2, mg.Step>) -> List<&2, String>:
  match steps:
    case Nil{}:
      []
    case Con{st, rest}:
      List.append(&2, String, mg.cmd(st), mg.cmds(rest))

# the refused script's name, if one is
def mg.bad(steps: List<&2, mg.Step>) -> Maybe<&2, String>:
  match steps:
    case Nil{}:
      None{}
    case Con{mg.Bad{name}, rest}:
      Some{name}
    case Con{st, rest}:
      mg.bad(rest)

# The plan
# --------

def mg.decide.eq(same: Bool, name: String, more: Unit -> List<&2, mg.Step>) -> List<&2, mg.Step>:
  match same:
    case True{}:
      mg.Ok{name} <> more(Unit{})
    case False{}:
      [mg.Bad{name}]

def mg.decide.was(c: String, s: mg.Script, more: Unit -> List<&2, mg.Step>) -> List<&2, mg.Step>:
  match s:
    case mg.Script{name, text, +sum}:
      mg.decide.eq(String.eq(c, sum), name, more)

# a script, given its row's checksum (or null)
def mg.decide(j: J.js.Json, s: mg.Script, more: Unit -> List<&2, mg.Step>) -> List<&2, mg.Step>:
  match j:
    case J.js.Str{c}:
      mg.decide.was(c, s, more)
    case x:
      mg.Run{s} <> more(Unit{})

# executeMigration's choice for each script, in order, up to the first
# refused
def mg.plan(ss: List<&2, mg.Script>, seen: List<&2, J.js.Json>) -> List<&2, mg.Step>:
  match ss seen:
    case Con{s, rest} Con{j, js}:
      mg.decide(j, s, u => mg.plan(rest, js))
    case _ _:
      []

# Scripts
# -------

def mg.same(a: List<&2, U32>, b: List<&2, U32>) -> Bool:
  match a b:
    case Nil{} Nil{}:
      True{}
    case Con{x, xs} Con{y, ys}:
      U32.is_eq(x, y) && mg.same(xs, ys)
    case _ _:
      False{}

def mg.nul(bs: List<&2, U32>) -> Bool:
  match bs:
    case Nil{}:
      False{}
    case Con{b, t}:
      U32.is_eq(b, 0) || mg.nul(t)

# why a script cannot go to psql as an argument (None: it can)
def mg.unfit(+bs: List<&2, U32>, text: String) -> Maybe<&2, String>:
  Bool.pick(Maybe<&2, String>, Bool.not(mg.same(W.wr.utf8.of(text), bs)), Some{"is not UTF-8"},
    Bool.pick(Maybe<&2, String>, mg.nul(bs), Some{"has a NUL byte"},
      Bool.pick(Maybe<&2, String>, Nat.is_gt(List.length(&2, U32, bs), 131071n), Some{"is longer than 128 KiB, more than psql may be given as an argument"}, None{})))

def mg.fit(m: Maybe<&2, String>, +name: String, text: String, sum: String) -> Result<&2, &2, String, mg.Script>:
  match m:
    case Some{why}:
      Fail{name ++ " " ++ why}
    case None{}:
      Done{mg.Script{name, text, sum}}

def mg.of.text(+name: String, +bs: List<&2, U32>, +text: String) -> Result<&2, &2, String, mg.Script>:
  mg.fit(mg.unfit(bs, text), name, text, Rx.rx.b64(False{}, True{}, M.md5.digest(bs)))

# a script from its file's bytes
def mg.of(name: String, +bs: List<&2, U32>) -> Result<&2, &2, String, mg.Script>:
  mg.of.text(name, bs, W.wr.utf8(bs))

# A file's bytes
# --------------

def mg.read.end(done: Bool, f: File, acc: List<&2, U32>, more: File -> List<&2, U32> -> IO(Result<&2, &2, String, List<&2, U32>>)) -> IO(Result<&2, &2, String, List<&2, U32>>):
  match done:
    case True{}:
      do IO<Result<&2, &2, String, List<&2, U32>>>:
        File.close(f)
        return Done{acc}
    case False{}:
      more(f, acc)

def mg.read.got(r: File & Result<&1, &1, U32 & String, List<&2, U32>>, acc: List<&2, U32>, more: File -> List<&2, U32> -> IO(Result<&2, &2, String, List<&2, U32>>)) -> IO(Result<&2, &2, String, List<&2, U32>>):
  match r:
    case (f, Fail{(c, e)}):
      do IO<Result<&2, &2, String, List<&2, U32>>>:
        File.close(f)
        return Fail{e}
    case (f, Done{+bs}):
      mg.read.end(List.is_empty(&2, U32, bs), f, List.append(&2, U32, acc, bs), more)

# read to its end, 64 KiB at a time, at most 4 MiB
def mg.read.go(fuel: Nat, f: File, acc: List<&2, U32>) -> IO(Result<&2, &2, String, List<&2, U32>>):
  match fuel:
    case 0n:
      do IO<Result<&2, &2, String, List<&2, U32>>>:
        File.close(f)
        return Fail{"longer than 4 MiB"}
    case 1n+p:
      do IO<Result<&2, &2, String, List<&2, U32>>>:
        r : File & Result<&1, &1, U32 & String, List<&2, U32>> <- File.read_bytes(f, 65536)
        mg.read.got(r, acc, g => a => mg.read.go(p, g, a))

def mg.read.open(r: Result<&1, &1, U32 & String, File>) -> IO(Result<&2, &2, String, List<&2, U32>>):
  match r:
    case Fail{(c, e)}:
      IO.pure(Result<&2, &2, String, List<&2, U32>>, Fail{e})
    case Done{f}:
      mg.read.go(64n, f, [])

def mg.read(path: String) -> IO(Result<&2, &2, String, List<&2, U32>>):
  do IO<Result<&2, &2, String, List<&2, U32>>>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "r")
    mg.read.open(r)

# The directory's scripts
# -----------------------

def mg.keep(dot: Bool, n: String, rest: List<&2, String>) -> List<&2, String>:
  match dot:
    case True{}:
      rest
    case False{}:
      n <> rest

# the names but those starting with "." (scriptsInDirectory's filter)
def mg.visible(ns: List<&2, String>) -> List<&2, String>:
  match ns:
    case Nil{}:
      []
    case Con{+n, rest}:
      mg.keep(String.starts_with(n, "."), n, mg.visible(rest))

def mg.load.got(name: String, r: Result<&2, &2, String, List<&2, U32>>) -> Result<&2, &2, String, mg.Script>:
  match r:
    case Fail{e}:
      Fail{"cannot read " ++ name ++ ": " ++ e}
    case Done{bs}:
      mg.of(name, bs)

def mg.push(s: mg.Script, rs: Result<&2, &2, String, List<&2, mg.Script>>) -> Result<&2, &2, String, List<&2, mg.Script>>:
  match rs:
    case Fail{e}:
      Fail{e}
    case Done{xs}:
      Done{s <> xs}

def mg.cons(r: Result<&2, &2, String, mg.Script>, more: Unit -> IO(Result<&2, &2, String, List<&2, mg.Script>>)) -> IO(Result<&2, &2, String, List<&2, mg.Script>>):
  match r:
    case Fail{e}:
      IO.pure(Result<&2, &2, String, List<&2, mg.Script>>, Fail{e})
    case Done{s}:
      IO.bind(Result<&2, &2, String, List<&2, mg.Script>>, Result<&2, &2, String, List<&2, mg.Script>>, more(Unit{}),
        rs => IO.pure(Result<&2, &2, String, List<&2, mg.Script>>, mg.push(s, rs)))

# each script read, in the names' order (the first that does not read or
# cannot go to psql stops it)
def mg.load(+dir: String, names: List<&2, String>) -> IO(Result<&2, &2, String, List<&2, mg.Script>>):
  match names:
    case Nil{}:
      IO.pure(Result<&2, &2, String, List<&2, mg.Script>>, Done{[]})
    case Con{+n, rest}:
      do IO<Result<&2, &2, String, List<&2, mg.Script>>>:
        r : Result<&2, &2, String, List<&2, U32>> <- mg.read(dir ++ "/" ++ n)
        mg.cons(mg.load.got(n, r), u => mg.load(dir, rest))

# psql
# ----

def mg.cs(cmds: List<&2, String>) -> List<&2, String>:
  match cmds:
    case Nil{}:
      []
    case Con{c, rest}:
      "-c" <> (c <> mg.cs(rest))

def mg.args(+one: Bool, +url: String, cmds: List<&2, String>) -> List<&2, String>:
  List.concat(&2, String, [["-X", "-q", "-A", "-t"], Bool.pick(List<&2, String>, one, ["-1"], []),
    ["-v", "ON_ERROR_STOP=1", "-d", url], mg.cs(cmds)])

# a list of text as Process.run takes it
def mg.lin(xs: List<&2, String>) -> List<String>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{x, rest}:
      Con{x, mg.lin(rest)}

# psql run on the commands (one: in one transaction); at most a day
def mg.psql(+psql: String, +url: String, +one: Bool, cmds: List<&2, String>) -> IO(Result<&1, &1, U32 & String, U32 & (String & String)>):
  Process.run(psql, mg.lin(mg.args(one, url, cmds)), "", 16777216, 86400000)

# The read (1.)
# -------------

def mg.seen.len(same: Bool, xs: List<&2, J.js.Json>) -> Result<&2, &2, String, List<&2, J.js.Json>>:
  match same:
    case True{}:
      Done{xs}
    case False{}:
      Fail{"psql's answer has not a checksum for each script"}

def mg.seen.json(+n: Nat, m: Maybe<&2, J.js.Json>) -> Result<&2, &2, String, List<&2, J.js.Json>>:
  match m:
    case Some{J.js.Arr{+xs}}:
      mg.seen.len(Nat.is_eq(List.length(&2, J.js.Json, xs), n), xs)
    case x:
      Fail{"psql's answer does not read as a JSON array"}

def mg.seen.st(ok: Bool, +n: Nat, out: String, err: String) -> Result<&2, &2, String, List<&2, J.js.Json>>:
  match ok:
    case False{}:
      Fail{String.trim(err)}
    case True{}:
      mg.seen.json(n, J.js.parse(out))

def mg.seen.of(+n: Nat, r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Result<&2, &2, String, List<&2, J.js.Json>>:
  match r:
    case Fail{(c, e)}:
      Fail{"cannot run psql: " ++ e}
    case Done{(+st, (out, err))}:
      mg.seen.st(U32.is_eq(st, 0), n, out, err)

# each script's row (its checksum, or null), read in a transaction rolled
# back; no scripts, nothing to read
def mg.seen(+psql: String, +url: String, +names: List<&2, String>) -> IO(Result<&2, &2, String, List<&2, J.js.Json>>):
  match names:
    case Nil{}:
      IO.pure(Result<&2, &2, String, List<&2, J.js.Json>>, Done{[]})
    case Con{x, rest}:
      IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, Result<&2, &2, String, List<&2, J.js.Json>>,
        mg.psql(psql, url, False{}, ["begin", mg.create(), mg.seen.sql(x <> rest), "rollback"]),
        r => IO.pure(Result<&2, &2, String, List<&2, J.js.Json>>, mg.seen.of(List.length(&2, String, x <> rest), r)))

# The writes (2.)
# ---------------

def mg.end(bad: Maybe<&2, String>) -> IO(Unit):
  match bad:
    case None{}:
      IO.print("migrations: ok")
    case Some{+n}:
      do IO<Unit>:
        IO.print("Fail:" ++ mg.tab() ++ n)
        IO.die(Unit, 1, "migration error: " ++ n)

def mg.notices.at(empty: Bool, err: String) -> IO(Unit):
  match empty:
    case True{}:
      IO.pure(Unit, Unit{})
    case False{}:
      IO.print_err(String.trim_end(err))

# psql's notices (a table already there) passed on, as libpq prints them
def mg.notices(+err: String) -> IO(Unit):
  mg.notices.at(String.is_empty(err), err)

def mg.ran.st(ok: Bool, +err: String, bad: Maybe<&2, String>) -> IO(Unit):
  match ok:
    case False{}:
      IO.die(Unit, 1, String.trim_end(err) ++ "\ndirecto-migrate: rolled back (nothing of this run is kept)")
    case True{}:
      do IO<Unit>:
        mg.notices(err)
        mg.end(bad)

def mg.ran(r: Result<&1, &1, U32 & String, U32 & (String & String)>, bad: Maybe<&2, String>) -> IO(Unit):
  match r:
    case Fail{(c, e)}:
      IO.die(Unit, 1, "directo-migrate: cannot run psql: " ++ e)
    case Done{(+st, (out, err))}:
      do IO<Unit>:
        IO.write(out)
        mg.ran.st(U32.is_eq(st, 0), err, bad)

def mg.write(+psql: String, +url: String, +names: List<&2, String>, +seen: List<&2, J.js.Json>, +plan: List<&2, mg.Step>) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, Unit,
    mg.psql(psql, url, True{}, List.concat(&2, String, [[mg.create(), mg.lock()], mg.guard(names, seen), mg.cmds(plan)])),
    r => mg.ran(r, mg.bad(plan)))

# The run
# -------

def mg.loaded(r: Result<&2, &2, String, List<&2, mg.Script>>) -> IO(List<&2, mg.Script>):
  match r:
    case Fail{e}:
      IO.die(List<&2, mg.Script>, 1, "migration error: " ++ e)
    case Done{ss}:
      IO.pure(List<&2, mg.Script>, ss)

def mg.seen.got(r: Result<&2, &2, String, List<&2, J.js.Json>>) -> IO(List<&2, J.js.Json>):
  match r:
    case Fail{e}:
      IO.die(List<&2, J.js.Json>, 1, "directo-migrate: " ++ e)
    case Done{xs}:
      IO.pure(List<&2, J.js.Json>, xs)

def mg.listed(+dir: String, r: Result<&1, &1, U32 & String, List<&2, String>>) -> IO(List<&2, String>):
  match r:
    case Fail{(c, e)}:
      IO.die(List<&2, String>, 1, "directo-migrate: " ++ dir ++ ": cannot list it (errno " ++ Nat.show(U32.to_nat(c)) ++ ")")
    case Done{ns}:
      IO.pure(List<&2, String>, mg.visible(ns))

def mg.planned(+psql: String, +url: String, +names: List<&2, String>, ss: List<&2, mg.Script>, +seen: List<&2, J.js.Json>) -> IO(Unit):
  mg.write(psql, url, names, seen, mg.plan(ss, seen))

def mg.migrate(+psql: String, +url: String, +dir: String) -> IO(Unit):
  do IO<Unit>:
    IO.print("Initializing schema")
    l : Result<&1, &1, U32 & String, List<&2, String>> <- Fs.fs.ls.raw(dir)
    +names : List<&2, String> <- mg.listed(dir, l)
    r : Result<&2, &2, String, List<&2, mg.Script>> <- mg.load(dir, names)
    ss : List<&2, mg.Script> <- mg.loaded(r)
    s : Result<&2, &2, String, List<&2, J.js.Json>> <- mg.seen(psql, url, names)
    +seen : List<&2, J.js.Json> <- mg.seen.got(s)
    mg.planned(psql, url, names, ss, seen)

# Settings
# --------

def mg.env(r: Result<&1, &1, U32 & String, String>) -> Maybe<&2, String>:
  match r:
    case Done{s}:
      Some{s}
    case Fail{e}:
      None{}

# an environment variable, if set (even to "")
def mg.getenv(name: String) -> IO(Maybe<&2, String>):
  IO.bind(Result<&1, &1, U32 & String, String>, Maybe<&2, String>, IO.get_env(name), r => IO.pure(Maybe<&2, String>, mg.env(r)))

# a variable Migrate.hs requires (requireEnv)
def mg.need(+k: String, m: Maybe<&2, String>) -> IO(String):
  match m:
    case Some{v}:
      IO.pure(String, v)
    case None{}:
      IO.die(String, 1, "missing env: " ++ k)

def mg.or(+d: String, m: Maybe<&2, String>) -> String:
  match m:
    case Some{v}:
      v
    case None{}:
      d

# The password: to PGPASSFILE (as the backend does, Main.bend's sv.pass)
def mg.status.ok(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Bool:
  match r:
    case Done{(+st, out)}:
      U32.is_eq(st, 0)
    case Fail{e}:
      False{}

def mg.wrote(r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Bool):
  match r:
    case (f, Done{u}):
      do IO<Bool>:
        File.close(f)
        return True{}
    case (f, Fail{e}):
      do IO<Bool>:
        File.close(f)
        return False{}

def mg.write.open(+text: String, r: Result<&1, &1, U32 & String, File>) -> IO(Bool):
  match r:
    case Fail{e}:
      IO.pure(Bool, False{})
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, Unit>, Bool, File.write(f, text), x => mg.wrote(x))

# a file written whole; its mode then 0600 (chmod run as a program: Base
# has no call for it)
def mg.write.private(+path: String, +text: String) -> IO(Bool):
  do IO<Bool>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "w")
    ok : Bool <- mg.write.open(text, r)
    c : Result<&1, &1, U32 & String, U32 & (String & String)> <- Process.run("chmod", ["600", path], "", 4096, 10000)
    return ok && mg.status.ok(c)

def mg.pass.at(ok: Bool, +url: String, +bare: String) -> IO(String):
  match ok:
    case True{}:
      IO.pure(String, bare)
    case False{}:
      do IO<String>:
        IO.print_err("directo-migrate: could not write PGPASSFILE; psql gets DATABASE_URL with its password")
        return url

def mg.pass.file(+url: String, +line: String, file: Maybe<&2, String>) -> IO(String):
  match file:
    case None{}:
      do IO<String>:
        IO.print_err("directo-migrate: DATABASE_URL has a password and PGPASSFILE is not set; psql gets it on its command line")
        return url
    case Some{+path}:
      IO.bind(Bool, String, mg.write.private(path, line), ok => mg.pass.at(ok, url, Cn.cn.bare(url)))

# the URL psql is given: without its password, which goes to PGPASSFILE
def mg.pass(+url: String, m: Maybe<&2, String>) -> IO(String):
  match m:
    case None{}:
      IO.pure(String, url)
    case Some{+line}:
      IO.bind(Maybe<&2, String>, String, mg.getenv("PGPASSFILE"), f => mg.pass.file(url, line, f))

#   directo-migrate     (DATABASE_URL, MIGRATIONS_DIR)
def main() -> IO(Unit):
  do IO<Unit>:
    mu : Maybe<&2, String> <- mg.getenv("DATABASE_URL")
    +url : String <- mg.need("DATABASE_URL", mu)
    md : Maybe<&2, String> <- mg.getenv("MIGRATIONS_DIR")
    +dir : String <- mg.need("MIGRATIONS_DIR", md)
    mp : Maybe<&2, String> <- mg.getenv("DIRECTO_PSQL")
    +bare : String <- mg.pass(url, Cn.cn.line(url))
    mg.migrate(mg.or("psql", mp), bare, dir)
