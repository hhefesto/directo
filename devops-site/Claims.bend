import Base
import ./Doc.bend as D
import ./Deck.bend as Dk

# Every claim, table and card of the deck with its kind and its source, one
# per line (slide, kind, text, source; tab-separated), as README.md lists
# them.

def card.lines(+k: Nat, cs: List<&2, D.Card>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{D.Card{b, w, +s, r}, rest}:
      Nat.show(k) ++ "\t" ++ D.kind.name(s) ++ "\t" ++ b ++ ": " ++ w ++ "\t" ++ r ++ "\n" ++ card.lines(k, rest)

def vrows.lines(+k: Nat, rs: List<&2, D.VRow>) -> String:
  match rs:
    case Nil{}:
      ""
    case Con{D.VHead{w, r}, rest}:
      Nat.show(k) ++ "\tchart\t" ++ w ++ "\t" ++ r ++ "\n" ++ vrows.lines(k, rest)
    case Con{D.VBar{who, v, p, s, ra}, rest}:
      Nat.show(k) ++ "\tbar\t" ++ who ++ ": " ++ v ++ " " ++ ra ++ "\t\n" ++ vrows.lines(k, rest)

def block.line(+k: Nat, b: D.Block) -> String:
  match b:
    case D.P{s}:
      ""
    case D.Ul{xs}:
      ""
    case D.Claim{+s, x, r}:
      Nat.show(k) ++ "\t" ++ D.kind.name(s) ++ "\t" ++ x ++ "\t" ++ r ++ "\n"
    case D.Tbl{h, rs, r}:
      Nat.show(k) ++ "\ttable\t" ++ String.join(h, " | ") ++ "\t" ++ r ++ "\n"
    case D.Pre{s}:
      ""
    case D.Cards{cs}:
      card.lines(k, cs)
    case D.Note{s}:
      Nat.show(k) ++ "\tnote\t" ++ s ++ "\t\n"
    case D.Links{ls}:
      ""
    case D.Versus{rs, n}:
      vrows.lines(k, rs)
    case D.Anim{i, c, r, bs, ss, hs, s}:
      Nat.show(k) ++ "\tanimation\t" ++ i ++ ": " ++ Nat.show(List.length(&2, D.Hop, hs)) ++ " steps\t" ++ s ++ "\n"
    case D.Projs{ps, r}:
      Nat.show(k) ++ "\tprojects\t" ++ Nat.show(List.length(&2, D.Proj, ps)) ++ " projects, each a link\t" ++ r ++ "\n"
    case D.Laws{h, ls, r}:
      Nat.show(k) ++ "\tlaws\t" ++ Nat.show(List.length(&2, D.Law, ls)) ++ " laws, each with its code\t" ++ r ++ "\n"

def blocks.lines(+k: Nat, bs: List<&2, D.Block>) -> String:
  match bs:
    case Nil{}:
      ""
    case Con{b, rest}:
      block.line(k, b) ++ blocks.lines(k, rest)

def lines(ss: List<&2, D.Slide>, +k: Nat) -> String:
  match ss:
    case Nil{}:
      ""
    case Con{D.Slide{a, t, body}, rest}:
      Nat.show(k) ++ "\tslide\t" ++ t ++ "\t\n" ++ blocks.lines(k, body) ++ lines(rest, 1n+k)

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(lines(Dk.deck(), 1n))
