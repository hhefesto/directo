import Base

# Gen: a page's state written as Bend (Bend has no record update): a record
# of the fields given, its first value, and for each field a getter and a
# setter. ClientGen.bend and AdminGen.bend name the fields and print the
# module (`bend ClientGen.bend > ClientState.bend`), so a field added there
# changes no other line. After mugen-app's web/StateGen.bend.
#
# Every def is prefixed `gen.` (a program's defs share one namespace).

type gen.Field is Data:
  gen.Field{+name: String, +ty: String, +init: String}

# The names a pattern on the record binds: f0, f1, ..., `hole` for field i.
def gen.name.pick(here: Bool, +j: U32, +hole: String) -> String:
  match here:
    case True{}:
      hole
    case False{}:
      "f" ++ U32.show(j)

def gen.names.go(fs: List<&2, gen.Field>, +j: U32, +i: U32, +hole: String) -> List<&2, String>:
  match fs:
    case Nil{}:
      []
    case Con{f, rest}:
      gen.name.pick(U32.is_eq(j, i), j, hole) <> gen.names.go(rest, (j + 1 : U32), i, hole)

def gen.names(+fs: List<&2, gen.Field>, +i: U32, +hole: String) -> String:
  String.join(gen.names.go(fs, 0, i, hole), ", ")

def gen.decls(fs: List<&2, gen.Field>) -> List<&2, String>:
  match fs:
    case Nil{}:
      []
    case Con{gen.Field{n, t, d}, rest}:
      ("+" ++ n ++ ": " ++ t) <> gen.decls(rest)

def gen.inits(fs: List<&2, gen.Field>) -> List<&2, String>:
  match fs:
    case Nil{}:
      []
    case Con{gen.Field{n, t, d}, rest}:
      d <> gen.inits(rest)

# field i's getter and setter (p: the defs' prefix, R: the record's name)
def gen.accessors(+all: List<&2, gen.Field>, +p: String, +r: String, fs: List<&2, gen.Field>, +i: U32) -> List<&2, String>:
  match fs:
    case Nil{}:
      []
    case Con{gen.Field{+n, +t, d}, rest}:
      List.append(&2, String,
        ["",
         "def " ++ p ++ n ++ "(+s: " ++ r ++ ") -> " ++ t ++ ":",
         "  match s:",
         "    case " ++ r ++ "{" ++ gen.names(all, i, "v") ++ "}:",
         "      v",
         "",
         "def " ++ p ++ n ++ ".to(+s: " ++ r ++ ", +v: " ++ t ++ ") -> " ++ r ++ ":",
         "  match s:",
         "    case " ++ r ++ "{" ++ gen.names(all, i, "old") ++ "}:",
         "      " ++ r ++ "{" ++ gen.names(all, i, "v") ++ "}"],
        gen.accessors(all, p, r, rest, (i + 1 : U32)))

# the module: its imports, then the record, its first value, the accessors
def gen.lines(+fs: List<&2, gen.Field>, +imports: List<&2, String>, +p: String, +r: String, +what: String) -> List<&2, String>:
  List.append(&2, String,
    List.append(&2, String, imports,
      ["",
       "# Written by " ++ what ++ ": the page's state, its first value, and a getter",
       "# and a setter for each field (every def is prefixed `" ++ p ++ "`).",
       "",
       "type " ++ r ++ " is Data:",
       "  " ++ r ++ "{" ++ String.join(gen.decls(fs), ", ") ++ "}",
       "",
       "def " ++ p ++ "init() -> " ++ r ++ ":",
       "  " ++ r ++ "{" ++ String.join(gen.inits(fs), ", ") ++ "}"]),
    gen.accessors(fs, p, r, fs, 0))

def gen.module(+fs: List<&2, gen.Field>, +imports: List<&2, String>, +p: String, +r: String, +what: String) -> String:
  String.join(gen.lines(fs, imports, p, r, what), "\n")
