import Base
import ./Deploy.bend as D

# directo-roll: a deploy of directo's backend that keeps the site up.
#
#   directo-roll BUNDLE UNIT_A PORT_A TOKEN_A UNIT_B PORT_B TOKEN_B
#
# The NixOS module runs it (the unit directo-roll, restarted by each switch
# that changes either instance) after a switch that restarted neither. It
#
# 1. gates: the migrations in BUNDLE that the running release's bundle did
#    not have must hold no contract (Deploy.bend's Gate). A refused release
#    runs nothing: it prints each contract and exits 1, and both instances go
#    on serving the release they run;
# 2. migrates: BUNDLE's directo-migrate, with the unit's environment
#    (DATABASE_URL, MIGRATIONS_DIR, DIRECTO_PSQL, PGPASSFILE); its failure
#    (exit 1) leaves the instances as they are;
# 3. rolls: looks at both instances, does what Deploy.bend's Roll.next says
#    (restart one, wait half a second, or stop: done), and looks again. An
#    instance restarted that does not answer in 120 s stops the roll (exit 1)
#    with the other one serving, as Roll.next never restarts it then.
#
# An instance is up when GET http://127.0.0.1:PORT/api/products answers 200;
# fresh when this roll restarted it for this release: its state file
# (STATE/UNIT) holds TOKEN and the unit's InvocationID of now. TOKEN is the
# unit's file (its store path), so an instance whose unit is unchanged since
# its last roll, and that has not restarted since, is fresh already.
#
# The state: STATE_DIRECTORY (systemd's StateDirectory), else
# /var/lib/directo-roll. STATE/bundle is the release last rolled to: the old
# release of the next roll. Before any roll, the old release is the bundle
# UNIT_A runs (/proc/PID/exe's store path); with UNIT_A not running, there is
# none, and the gate has nothing to compare.
#
# What it runs, Base having no call for them: systemctl, curl, cat, readlink.

type Ran is Data:
  Ran{code: U32, out: String}

type Cfg is Data:
  Cfg{bundle: String, ua: String, pa: String, ta: String, ub: String, pb: String, tb: String, dir: String}

def got(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Ran:
  match r:
    case Done{(code, (out, err))}:
      Ran{code, String.append(out, err)}
    case Fail{(code, msg)}:
      Ran{127, msg}

def got.out(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Ran:
  match r:
    case Done{(code, (out, err))}:
      Ran{code, out}
    case Fail{(code, msg)}:
      Ran{127, ""}

def run(prog: String, args: List<String>, ms: U32) -> IO(Ran):
  do IO<Ran>:
    r : Result<&1, &1, U32 & String, U32 & (String & String)> <- Process.run(prog, args, "", 16777216, ms)
    return got(r)

# stdout only, trimmed ("" when the program fails)
def out.ok(ok: Bool, o: String) -> String:
  match ok:
    case True{}:
      String.trim(o)
    case False{}:
      ""

def out.of(r: Ran) -> String:
  match r:
    case Ran{+c, o}:
      out.ok(U32.is_eq(c, 0), o)

def run.out(prog: String, args: List<String>, ms: U32) -> IO(String):
  do IO<String>:
    r : Result<&1, &1, U32 & String, U32 & (String & String)> <- Process.run(prog, args, "", 16777216, ms)
    return out.of(got.out(r))

def ran.ok(r: Ran) -> Bool:
  match r:
    case Ran{c, o}:
      U32.is_eq(c, 0)

def ran.text(r: Ran) -> String:
  match r:
    case Ran{c, o}:
      o

# Files
# -----

def rd(path: String) -> IO(String):
  run.out("cat", [path], 10000)

def wr.done(r: File & Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  match r:
    case (f, x):
      File.close(f)

def wr.open(+path: String, text: String, r: Result<&1, &1, U32 & String, File>) -> IO(Unit):
  match r:
    case Fail{e}:
      IO.print_err("directo-roll: cannot write " ++ path)
    case Done{f}:
      IO.bind(File & Result<&1, &1, U32 & String, Unit>, Unit, File.write(f, text), x => wr.done(x))

def wr(+path: String, text: String) -> IO(Unit):
  do IO<Unit>:
    r : Result<&1, &1, U32 & String, File> <- File.open(path, "w")
    wr.open(path, text, r)

def lines.put(l: String, rest: List<&2, String>, empty: Bool) -> List<&2, String>:
  match empty:
    case True{}:
      rest
    case False{}:
      l <> rest

def lines.go(ls: List<&2, String>) -> List<&2, String>:
  match ls:
    case Nil{}:
      []
    case Con{+l, rest}:
      lines.put(l, lines.go(rest), String.is_empty(l))

def lines(+o: String) -> List<&2, String>:
  lines.go(String.lines(o))

# the names in a directory ("" when it is not there), sorted
def ls(dir: String) -> IO(List<&2, String>):
  do IO<List<&2, String>>:
    o : String <- run.out("ls", ["-1", dir], 10000)
    return lines(o)

# Settings
# --------

def cfg.bundle(c: Cfg) -> String:
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      b

def cfg.dir(c: Cfg) -> String:
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      d

def cfg.ua(c: Cfg) -> String:
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      ua

def migs(+bundle: String) -> String:
  bundle ++ "/share/directo/migrations"

# The old release
# ---------------

# a path's store path: /nix/store/NAME
def store.of(ps: List<&2, String>) -> String:
  match ps:
    case "" <> "nix" <> "store" <> n <> rest:
      "/nix/store/" ++ n
    case _:
      ""

def old.exe(+unit: String) -> IO(String):
  do IO<String>:
    pid : String <- run.out("systemctl", ["show", "-p", "MainPID", "--value", unit], 10000)
    exe : String <- run.out("readlink", ["-f", "/proc/" ++ pid ++ "/exe"], 10000)
    return store.of(String.split(exe, '/'))

def old.pick(+unit: String, s: String, empty: Bool) -> IO(String):
  match empty:
    case True{}:
      old.exe(unit)
    case False{}:
      IO.pure(String, s)

def old(+c: Cfg) -> IO(String):
  do IO<String>:
    +s : String <- rd(cfg.dir(c) ++ "/bundle")
    old.pick(cfg.ua(c), s, String.is_empty(s))

# The gate
# --------

def gate.each(+dir: String, +held: String, ns: List<&2, String>, acc: List<&2, String>) -> IO(List<&2, String>):
  match ns:
    case Nil{}:
      IO.pure(List<&2, String>, acc)
    case Con{+n, rest}:
      do IO<List<&2, String>>:
        +t : String <- rd(dir ++ "/" ++ n)
        h : String <- rd(held ++ "/" ++ n)
        gate.each(dir, held, rest, D.Gate.app(acc, D.Gate.judge(String.eq(h, t), n, t)))

def say.each(ls: List<&2, String>) -> IO(Unit):
  match ls:
    case Nil{}:
      IO.pure(Unit, Unit{})
    case Con{l, rest}:
      do IO<Unit>:
        IO.print_err("directo-roll: refused: " ++ l)
        say.each(rest)

def gate.end(+old: String, bad: List<&2, String>, ok: Bool) -> IO(Unit):
  match ok:
    case True{}:
      IO.print("directo-roll: gate: passed: every contract among the new migrations (if any) is one the running release holds back")
    case False{}:
      do IO<Unit>:
        say.each(bad)
        IO.die(Unit, 1, "directo-roll: a migration new to this release is a contract (Deploy.bend's Gate): nothing was run, and the instances keep serving " ++ old)

def gate.run(+c: Cfg, +old: String) -> IO(Unit):
  do IO<Unit>:
    ns : List<&2, String> <- ls(migs(cfg.bundle(c)))
    os : List<&2, String> <- ls(migs(old))
    +fresh : List<&2, String> = D.Gate.new(ns, os)
    IO.print("directo-roll: old release " ++ old ++ "; new migrations: " ++ String.join(fresh, " "))
    +bad : List<&2, String> <- gate.each(migs(cfg.bundle(c)), old ++ "/share/directo/held", fresh, [])
    gate.end(old, bad, List.is_empty(&2, String, bad))

# with no old release (none ran), nothing to compare
def gate.pick(+c: Cfg, +old: String, none: Bool) -> IO(Unit):
  match none:
    case True{}:
      IO.print("directo-roll: no old release running: the gate has nothing to compare")
    case False{}:
      gate.run(c, old)

def gate(+c: Cfg, +old: String) -> IO(Unit):
  gate.pick(c, old, String.is_empty(old))

# The migrations
# --------------

def migrate.end.ok(ok: Bool, o: String) -> IO(Unit):
  match ok:
    case True{}:
      IO.print(String.trim_end(o))
    case False{}:
      IO.die(Unit, 1, String.trim_end(o) ++ "\ndirecto-roll: the migrations failed; no instance was restarted")

def migrate.end(r: Ran) -> IO(Unit):
  match r:
    case Ran{+c, o}:
      migrate.end.ok(U32.is_eq(c, 0), o)

def migrate(+c: Cfg) -> IO(Unit):
  do IO<Unit>:
    r : Ran <- run(cfg.bundle(c) ++ "/bin/directo-migrate", [], 600000)
    migrate.end(r)

# The instances
# -------------

def up(+port: String) -> IO(Bool):
  do IO<Bool>:
    o : String <- run.out("curl", ["-s", "-o", "/dev/null", "-w", "%{http_code}", "-m", "2", "http://127.0.0.1:" ++ port ++ "/api/products"], 10000)
    return String.eq(o, "200")

def inv(+unit: String) -> IO(String):
  run.out("systemctl", ["show", "-p", "InvocationID", "--value", unit], 10000)

def fresh.of(+token: String, +i: String, s: String) -> Bool:
  Bool.not(String.is_empty(i)) && String.eq(s, token ++ " " ++ i)

def look(+dir: String, +unit: String, +port: String, +token: String) -> IO(D.Inst):
  do IO<D.Inst>:
    u : Bool <- up(port)
    +i : String <- inv(unit)
    s : String <- rd(dir ++ "/" ++ unit)
    return D.Inst{u, fresh.of(token, i, s)}

def look.a(+c: Cfg) -> IO(D.Inst):
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      look(d, ua, pa, ta)

def look.b(+c: Cfg) -> IO(D.Inst):
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      look(d, ub, pb, tb)

def restart(+dir: String, +unit: String, +token: String) -> IO(Unit):
  do IO<Unit>:
    IO.print("directo-roll: restarting " ++ unit)
    r : Ran <- run("systemctl", ["restart", unit], 300000)
    IO.print(String.trim_end(ran.text(r)))
    +i : String <- inv(unit)
    wr(dir ++ "/" ++ unit, token ++ " " ++ i)

def restart.a(+c: Cfg) -> IO(Unit):
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      restart(d, ua, ta)

def restart.b(+c: Cfg) -> IO(Unit):
  match c:
    case Cfg{b, ua, pa, ta, ub, pb, tb, d}:
      restart(d, ub, tb)

def show.b(b: Bool, t: String, f: String) -> String:
  match b:
    case True{}:
      t
    case False{}:
      f

def show(i: D.Inst) -> String:
  match i:
    case D.Inst{u, f}:
      show.b(u, "up", "down") ++ "," ++ show.b(f, "fresh", "stale")

# The roll: n looks at most; left, the looks a restarted instance has left
# to come up (240: 120 s)
def roll(n: Nat, act: D.Act, left: Nat, +c: Cfg) -> IO(Unit):
  match n act left:
    case 0n _ _:
      IO.die(Unit, 1, "directo-roll: out of looks")
    case 1n+p D.RestartA{} _:
      do IO<Unit>:
        restart.a(c)
        +a : D.Inst <- look.a(c)
        +b : D.Inst <- look.b(c)
        roll(p, D.Roll.next(a, b), 240n, c)
    case 1n+p D.RestartB{} _:
      do IO<Unit>:
        restart.b(c)
        +a : D.Inst <- look.a(c)
        +b : D.Inst <- look.b(c)
        roll(p, D.Roll.next(a, b), 240n, c)
    case 1n+p D.Await{} 0n:
      IO.die(Unit, 1, "directo-roll: a restarted instance does not answer after 120 s; the roll stops here, the other instance serving")
    case 1n+p D.Await{} 1n+q:
      do IO<Unit>:
        IO.sleep(500)
        +a : D.Inst <- look.a(c)
        +b : D.Inst <- look.b(c)
        roll(p, D.Roll.next(a, b), q, c)
    case 1n+p D.Rolled{} _:
      do IO<Unit>:
        wr(cfg.dir(c) ++ "/bundle", cfg.bundle(c))
        IO.print("directo-roll: done: both instances run " ++ cfg.bundle(c) ++ " and answer")

def main.cfg(+c: Cfg) -> IO(Unit):
  do IO<Unit>:
    +o : String <- old(c)
    gate(c, o)
    migrate(c)
    +a : D.Inst <- look.a(c)
    +b : D.Inst <- look.b(c)
    IO.print("directo-roll: A " ++ show(a) ++ ", B " ++ show(b))
    roll(255n, D.Roll.next(a, b), 240n, c)

def usage() -> String:
  "usage: directo-roll BUNDLE UNIT_A PORT_A TOKEN_A UNIT_B PORT_B TOKEN_B"

def state.dir(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{s}:
      s
    case Fail{e}:
      "/var/lib/directo-roll"

def main.args(xs: List<String>, d: String) -> IO(Unit):
  match xs:
    case _ <> b <> ua <> pa <> ta <> ub <> pb <> tb <> Nil{}:
      main.cfg(Cfg{b, ua, pa, ta, ub, pb, tb, d})
    case _:
      IO.die(Unit, 2, usage())

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    r : Result<&1, &1, U32 & String, String> <- IO.get_env("STATE_DIRECTORY")
    main.args(argv, state.dir(r))
