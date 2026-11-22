import Base
import ../Md5.bend as M
import ../../../bend-wire/Wire.bend as W
import ../../../bend-radix/Radix.bend as Rx

# Md5 on examples: RFC 1321's test suite (A.5), then padding's edges
# (55, 56, 63, 64, 65, 119, 120 and 128 bytes: the length's 8 bytes just
# fitting, just not, a block exactly, ...; the digests from coreutils'
# md5sum), and bytes past ASCII; last, one checksum as the migrator writes
# it (base 64, padded). Each line "ok" or "BAD".

def pr.line(+name: String, +got: String, +want: String) -> String:
  Bool.pick(String, String.eq(got, want), "ok  ", "BAD ") ++ name ++ ": " ++ got

def pr.hex(s: String) -> String:
  Rx.rx.hex(M.md5.digest(W.wr.utf8.of(s)))

def pr.as(n: Nat) -> String:
  String.repeat("a", n)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(pr.line("\"\"", pr.hex(""), "d41d8cd98f00b204e9800998ecf8427e"))
    IO.print(pr.line("a", pr.hex("a"), "0cc175b9c0f1b6a831c399e269772661"))
    IO.print(pr.line("abc", pr.hex("abc"), "900150983cd24fb0d6963f7d28e17f72"))
    IO.print(pr.line("message digest", pr.hex("message digest"), "f96b697d7cb7938d525a2f31aaf161d0"))
    IO.print(pr.line("a..z", pr.hex("abcdefghijklmnopqrstuvwxyz"), "c3fcd3d76192e4007dfb496cca67e13b"))
    IO.print(pr.line("A..Za..z0..9", pr.hex("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"), "d174ab98d277d9f5a5611c2c9f419d9f"))
    IO.print(pr.line("8 x 1234567890", pr.hex(String.repeat("1234567890", 8n)), "57edf4a22be3c955ac49da2e2107b67a"))
    IO.print(pr.line("55 a", pr.hex(pr.as(55n)), "ef1772b6dff9a122358552954ad0df65"))
    IO.print(pr.line("56 a", pr.hex(pr.as(56n)), "3b0c8ac703f828b04c6c197006d17218"))
    IO.print(pr.line("63 a", pr.hex(pr.as(63n)), "b06521f39153d618550606be297466d5"))
    IO.print(pr.line("64 a", pr.hex(pr.as(64n)), "014842d480b571495a4a0363793f7367"))
    IO.print(pr.line("65 a", pr.hex(pr.as(65n)), "c743a45e0d2e6a95cb859adae0248435"))
    IO.print(pr.line("119 a", pr.hex(pr.as(119n)), "8a7bd0732ed6a28ce75f6dabc90e1613"))
    IO.print(pr.line("120 a", pr.hex(pr.as(120n)), "5f61c0ccad4cac44c75ff505e1f1e537"))
    IO.print(pr.line("128 a", pr.hex(pr.as(128n)), "e510683b3f5ffe4093d021808bc6ff70"))
    IO.print(pr.line("utf-8", pr.hex("é€😀\n"), "6658f1adbc7cd2611d7f66c2b54f6492"))
    IO.print(pr.line("base 64", Rx.rx.b64(False{}, True{}, M.md5.digest(W.wr.utf8.of("abc"))), "kAFQmDzST7DWlj99KOF/cg=="))
