import Base
import ./bend-frp/Web.bend as W

# A deck as data, and its view: what a slide says is in Deck.bend, how it
# looks is here. Each claim carries its kind and where it comes from, so
# the reader can tell what was measured from what is only planned.

# What kind of statement a claim is.
type Sort is Data:
  # Numbers someone measured: the source says when and where.
  KMeasured{}
  # What a document says, not measured again for this deck.
  KClaimed{}
  # Held by tests (word for word, goldens), not by proof.
  KTested{}
  # A proof Bend's checker accepts (and BendTT's kernel, where it says so).
  KProved{}
  # Not done, or not known.
  KOpen{}
  # The user's decision.
  KDecided{}
  # Built, in a branch: the source says which and whether pushed.
  KDone{}
  # A direction someone proposes: nothing is built yet.
  KLead{}

type Card is Data:
  Card{+big: String, +what: String, +k: Sort, +src: String}

type Link is Data:
  Link{+text: String, +href: String}

# A comparison with master: whose bar it is (master's, or ours winning or
# losing against it).
type Side is Data:
  SMaster{}
  SWin{}
  SLose{}
  # The row a chart with no master row compares the others with.
  SBase{}
  # Neither faster nor slower than the row compared with.
  SEven{}

# A row of a comparison: a pair's heading and its source, or one bar (who,
# the value as the source writes it, its length in percent of the pair's
# longest, whose side, and the ratio against master).
type VRow is Data:
  VHead{+what: String, +src: String}
  VBar{+who: String, +val: String, +pct: Nat, +side: Side, +ratio: String}

type Block is Data:
  # A paragraph; `backticks` mark code.
  P{+s: String}
  Ul{+items: List<&2, String>}
  # A claim, its kind, and where it comes from.
  Claim{+k: Sort, +s: String, +src: String}
  # A table, and where its numbers come from.
  Tbl{+head: List<&2, String>, +rows: List<&2, List<&2, String>>, +src: String}
  Pre{+s: String}
  # Big numbers, each a claim.
  Cards{+cs: List<&2, Card>}
  Note{+s: String}
  Links{+ls: List<&2, Link>}
  # Bars against master, pair by pair, and a note on how they are drawn.
  Versus{+rows: List<&2, VRow>, +note: String}

type Slide is Data:
  Slide{+kicker: String, +title: String, +body: List<&2, Block>}

# Every claim names a source
# --------------------------

def filled(+s: String) -> Bool:
  Bool.not(String.is_empty(String.trim(s)))

def cards.sourced(cs: List<&2, Card>) -> Bool:
  match cs:
    case Nil{}:
      True{}
    case Con{Card{b, w, k, +src}, rest}:
      filled(src) && cards.sourced(rest)

# Every chart (a head and the bars under it) names its source: a bar comes
# after a head, and every head names one.
def vrows.from(rs: List<&2, VRow>, +seen: Bool) -> Bool:
  match rs:
    case Nil{}:
      True{}
    case Con{VHead{w, +src}, rest}:
      filled(src) && vrows.from(rest, True{})
    case Con{VBar{a, b, c, d, e}, rest}:
      seen && vrows.from(rest, seen)

def vrows.sourced(rs: List<&2, VRow>) -> Bool:
  vrows.from(rs, False{})

def block.sourced(b: Block) -> Bool:
  match b:
    case P{s}:
      True{}
    case Ul{xs}:
      True{}
    case Claim{k, s, +src}:
      filled(src)
    case Tbl{h, rs, +src}:
      filled(src)
    case Pre{s}:
      True{}
    case Cards{cs}:
      cards.sourced(cs)
    case Note{s}:
      True{}
    case Links{ls}:
      True{}
    case Versus{rs, n}:
      vrows.sourced(rs)

def blocks.sourced(bs: List<&2, Block>) -> Bool:
  match bs:
    case Nil{}:
      True{}
    case Con{b, rest}:
      block.sourced(b) && blocks.sourced(rest)

# Whether every claim, table and card of a deck names where it comes from.
def sourced(ss: List<&2, Slide>) -> Bool:
  match ss:
    case Nil{}:
      True{}
    case Con{Slide{k, t, body}, rest}:
      blocks.sourced(body) && sourced(rest)

# The view
# --------

def kind.name(k: Sort) -> String:
  match k:
    case KMeasured{}:
      "measured"
    case KClaimed{}:
      "claimed"
    case KTested{}:
      "tested"
    case KProved{}:
      "proved"
    case KOpen{}:
      "open"
    case KDecided{}:
      "decided"
    case KDone{}:
      "done"
    case KLead{}:
      "lead"

def spans.one(+code: Bool, +x: String, rest: List<&2, W.Html>) -> List<&2, W.Html>:
  match code:
    case True{}:
      W.el("code", [], [W.text(x)]) <> rest
    case False{}:
      W.text(x) <> rest

def spans.go(xs: List<&2, String>, +code: Bool) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{+x, t}:
      spans.one(code, x, spans.go(t, Bool.not(code)))

# A text with `code` in backticks, as nodes.
def spans(s: String) -> List<&2, W.Html>:
  spans.go(String.split(s, '`'), False{})

def tag(+k: Sort) -> W.Html:
  W.el("span", [W.cls("k k-" ++ kind.name(k))], [W.text(kind.name(k))])

def src(+s: String) -> W.Html:
  W.el("span", [W.cls("src")], [W.text(s)])

def items(xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{x, rest}:
      W.el("li", [], spans(x)) <> items(rest)

def cells(+t: String, xs: List<&2, String>) -> List<&2, W.Html>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{x, rest}:
      W.el(t, [], spans(x)) <> cells(t, rest)

def rows(rs: List<&2, List<&2, String>>) -> List<&2, W.Html>:
  match rs:
    case Nil{}:
      Nil{}
    case Con{r, rest}:
      W.el("tr", [], cells("td", r)) <> rows(rest)

def cards(cs: List<&2, Card>) -> List<&2, W.Html>:
  match cs:
    case Nil{}:
      Nil{}
    case Con{Card{b, w, +k, s}, rest}:
      W.el("div", [W.cls("card")],
        [W.el("b", [], [W.text(b)]), W.el("span", [W.cls("what")], spans(w)), W.el("span", [W.cls("meta")], [tag(k), src(s)])])
        <> cards(rest)

def links(ls: List<&2, Link>) -> List<&2, W.Html>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{Link{t, h}, rest}:
      W.el("li", [], [W.el("a", [W.Prop{"href", h}, W.Prop{"rel", "noopener"}], [W.text(t)])]) <> links(rest)

def side.name(s: Side) -> String:
  match s:
    case SMaster{}:
      "master"
    case SWin{}:
      "win"
    case SLose{}:
      "lose"
    case SBase{}:
      "base"
    case SEven{}:
      "even"

def vrows(rs: List<&2, VRow>) -> List<&2, W.Html>:
  match rs:
    case Nil{}:
      Nil{}
    case Con{VHead{w, s}, rest}:
      W.el("div", [W.cls("vh")], [W.el("b", [], spans(w)), src(s)]) <> vrows(rest)
    case Con{VBar{who, val, +pct, +side, ratio}, rest}:
      W.el("div", [W.cls("vb " ++ side.name(side))],
        [W.el("span", [W.cls("who")], spans(who)),
         W.el("span", [W.cls("track")], [W.el("span", [W.cls("fill"), W.Prop{"style", "width:" ++ Nat.show(pct) ++ "%"}], [])]),
         W.el("span", [W.cls("val")], [W.text(val)]),
         W.el("span", [W.cls("ratio")], [W.text(ratio)])]) <> vrows(rest)

def block(b: Block) -> W.Html:
  match b:
    case P{s}:
      W.el("p", [], spans(s))
    case Ul{xs}:
      W.el("ul", [], items(xs))
    case Claim{+k, s, r}:
      W.el("p", [W.cls("claim c-" ++ kind.name(k))], tag(k) <> List.append(&2, W.Html, spans(s), [src(r)]))
    case Tbl{h, rs, s}:
      W.el("figure", [W.cls("tbl")],
        [W.el("div", [W.cls("wide")],
           [W.el("table", [], [W.el("thead", [], [W.el("tr", [], cells("th", h))]), W.el("tbody", [], rows(rs))])]),
         W.el("figcaption", [], [src(s)])])
    case Pre{s}:
      W.el("pre", [], [W.el("code", [], [W.text(s)])])
    case Cards{cs}:
      W.el("div", [W.cls("cards")], cards(cs))
    case Note{s}:
      W.el("p", [W.cls("note")], spans(s))
    case Links{ls}:
      W.el("ul", [W.cls("links")], links(ls))
    case Versus{rs, n}:
      W.el("figure", [W.cls("versus")], List.append(&2, W.Html, vrows(rs), [W.el("figcaption", [], spans(n))]))

def blocks(bs: List<&2, Block>) -> List<&2, W.Html>:
  match bs:
    case Nil{}:
      Nil{}
    case Con{b, rest}:
      block(b) <> blocks(rest)

# Two digits: 7 is "07".
def num(+k: Nat) -> String:
  Bool.pick(String, Nat.is_lt(k, 10n), "0" ++ Nat.show(k), Nat.show(k))

# Slide k (from 0) of a deck, as a section; `more` follows the title (in the
# one-page view, a button that presents from here).
def slide(+k: Nat, s: Slide, more: List<&2, W.Html>) -> W.Html:
  match s:
    case Slide{kick, title, body}:
      W.keyed("section", "s" ++ Nat.show(k), [W.cls("slide"), W.Prop{"id", "s" ++ Nat.show(1n+k)}],
        W.el("div", [W.cls("kicker")], [W.el("span", [W.cls("no")], [W.text(num(1n+k))]), W.text(kick)])
        <> W.el("h2", [], spans(title))
        <> List.append(&2, W.Html, more, blocks(body)))

def title(s: Slide) -> String:
  match s:
    case Slide{k, t, b}:
      t
