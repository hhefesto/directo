import Base
import ../../bend-json/Json.bend as J
import ../../bend-wire/Wire.bend as W

# Http: HTTPS requests out (http-client-tls's job in the Haskell backend),
# sent by curl run as a program: Bend has no TLS (PORT.md says what it
# would need). What curl is told is a config on its stdin (`curl -q -K -`),
# never its command line, so an access token or a client secret in a
# header or a body is not where other users can read it (/proc/PID/cmdline).
#
# What it means. A request is a method, a URL, headers and a body; its
# answer, the status and the body (http-client's httpLbs: any status is an
# answer; only no answer at all is an error, which the backend turns into a
# 500 as an exception escaping a Servant handler does). Redirects are
# followed, as http-client follows them.
#
# Every def is prefixed `ht.` (a program's defs share one namespace).

type ht.Req is Data:
  ht.Req{method: String, url: String, headers: List<&2, W.wr.H>, body: Maybe<&2, String>}

type ht.Got is Data:
  ht.Got{status: String, body: String}

# A config's value: in double quotes, with \ " and the control characters
# curl's config reads escaped (\\ \" \t \n \r \v)
def ht.q.char(+c: U32) -> String:
  Bool.pick(String, U32.is_eq(c, 92), "\\\\",
    Bool.pick(String, U32.is_eq(c, 34), "\\\"",
      Bool.pick(String, U32.is_eq(c, 10), "\\n",
        Bool.pick(String, U32.is_eq(c, 13), "\\r",
          Bool.pick(String, U32.is_eq(c, 9), "\\t",
            Bool.pick(String, U32.is_eq(c, 11), "\\v", SCon{Chr{c}, SNil{}}))))))

def ht.q.go(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{Chr{+c}, rest}:
      ht.q.char(c) ++ ht.q.go(rest)

def ht.q(s: String) -> String:
  "\"" ++ ht.q.go(s) ++ "\""

def ht.opt(+k: String, v: String) -> String:
  k ++ " = " ++ ht.q(v) ++ "\n"

def ht.headers(hs: List<&2, W.wr.H>) -> String:
  match hs:
    case Nil{}:
      ""
    case Con{W.wr.H{n, v}, rest}:
      ht.opt("header", n ++ ": " ++ v) ++ ht.headers(rest)

def ht.data(m: Maybe<&2, String>) -> String:
  match m:
    case None{}:
      ""
    case Some{b}:
      ht.opt("data-binary", b)

# what curl is told for a request: the answer's body, then a line with its
# status
def ht.config(r: ht.Req) -> String:
  match r:
    case ht.Req{m, u, hs, b}:
      "silent\nshow-error\nlocation\nmax-redirs = 10\nmax-time = 60\n" ++ ht.opt("request", m) ++ ht.opt("url", u)
        ++ ht.headers(hs) ++ ht.data(b) ++ ht.opt("write-out", "\n%{http_code}")

# the output cut at its last newline: the body, and the status after it
def ht.split.at(nl: Bool, +c: U32, rest: String, st: String, more: String -> ht.Got) -> ht.Got:
  match nl:
    case True{}:
      ht.Got{String.reverse(st), String.reverse(rest)}
    case False{}:
      more(SCon{Chr{c}, st})

def ht.split.go(rs: String, st: String) -> ht.Got:
  match rs:
    case SNil{}:
      ht.Got{String.reverse(st), ""}
    case SCon{Chr{+c}, +rest}:
      ht.split.at(U32.is_eq(c, 10), c, rest, st, s => ht.split.go(rest, s))

def ht.split(out: String) -> ht.Got:
  ht.split.go(String.reverse(out), "")

def ht.got(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> Result<&2, &2, String, ht.Got>:
  match r:
    case Fail{(code, text)}:
      Fail{"curl did not run: " ++ text}
    case Done{(+st, (out, err))}:
      Bool.pick(Result<&2, &2, String, ht.Got>, U32.is_eq(st, 0), Done{ht.split(out)}, Fail{"curl: " ++ err})

# A request sent by curl (the program named): its answer, or why none came
def ht.send(+curl: String, r: ht.Req) -> IO(Result<&2, &2, String, ht.Got>):
  IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, Result<&2, &2, String, ht.Got>,
    Process.run(curl, ["-q", "-K", "-"], ht.config(r), 16777216, 90000),
    x => IO.pure(Result<&2, &2, String, ht.Got>, ht.got(x)))

def ht.body.json(g: ht.Got) -> Maybe<&2, J.js.Json>:
  match g:
    case ht.Got{s, b}:
      J.js.parse(b)

def ht.json.of(r: Result<&2, &2, String, ht.Got>) -> Result<&2, &2, String, Maybe<&2, J.js.Json>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{g}:
      Done{ht.body.json(g)}

# its body read as JSON (`decode . responseBody`: None when it does not read)
def ht.json(+curl: String, r: ht.Req) -> IO(Result<&2, &2, String, Maybe<&2, J.js.Json>>):
  IO.bind(Result<&2, &2, String, ht.Got>, Result<&2, &2, String, Maybe<&2, J.js.Json>>, ht.send(curl, r),
    x => IO.pure(Result<&2, &2, String, Maybe<&2, J.js.Json>>, ht.json.of(x)))
