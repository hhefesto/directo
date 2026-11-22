import Base
import ../Util.bend as U
import ../../../bend-wire/Wire.bend as W
import ../../../bend-radix/Radix.bend as Rx

# Util on examples: HMAC-SHA-256 on RFC 4231's test cases 1, 2 and 6 (a
# key longer than a block), `k=v` lists as kvPairs reads them, URL
# encoding as http-types writes it. Each line "ok" or "BAD".

def pr.line(+name: String, +got: String, +want: String) -> String:
  Bool.pick(String, String.eq(got, want), "ok  ", "BAD ") ++ name ++ ": " ++ got

def pr.kv(kvs: List<&2, U.ut.KV>) -> String:
  match kvs:
    case Nil{}:
      ""
    case Con{U.ut.KV{k, v}, rest}:
      "[" ++ k ++ "|" ++ v ++ "]" ++ pr.kv(rest)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(pr.line("hmac 1", Rx.rx.hex(U.ut.hmac(List.replicate(U32, 20n, 11), W.wr.utf8.of("Hi There"))),
      "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"))
    IO.print(pr.line("hmac 2", U.ut.hmac.hex("Jefe", W.wr.utf8.of("what do ya want for nothing?")),
      "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843"))
    IO.print(pr.line("hmac 6", Rx.rx.hex(U.ut.hmac(List.replicate(U32, 131n, 170), W.wr.utf8.of("Test Using Larger Than Block-Size Key - Hash Key First"))),
      "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54"))
    IO.print(pr.line("kvs cookie", pr.kv(U.ut.kvs(";", "a=1; directo_user=abc ;x; =y;  b = 2=3")), "[a|1][directo_user|abc][x|][|y][b | 2=3]"))
    IO.print(pr.line("enc", U.ut.enc("openid email profile/é~-_.*"), "openid%20email%20profile%2F%C3%A9~-_.%2A"))
