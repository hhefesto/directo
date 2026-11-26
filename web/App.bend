import Base
import ../bend-frp/Web.bend as W
import ../Nav.bend as N
import ../Doc.bend as D
import ../Deck.bend as Dk

# The deck as a bend-frp page: its state is Nav.bend's View, a fold of the
# inputs (keys, clicks, the address); its view is a function of that state.

def init() -> N.View:
  N.View{N.start(Dk.last()), False{}}

# The keys a view listens to: one slide at a time, every key Nav.key reads;
# the whole deck, only the one that flips back, so the page scrolls as usual.
def keys.list(+w: Bool) -> List<&2, String>:
  match w:
    case True{}:
      ["a", "Escape"]
    case False{}:
      ["ArrowRight", "ArrowLeft", "PageDown", "PageUp", " ", "S- ", "Home", "End", "l", "h", "a", "Escape"]

def keys.attrs(ks: List<&2, String>) -> List<&2, W.Attr>:
  match ks:
    case Nil{}:
      Nil{}
    case Con{+k, rest}:
      W.OnKey{k, "key:" ++ k} <> keys.attrs(rest)

def button(+tag: String, +label: String, +title: String) -> W.Html:
  W.el("button", [W.Prop{"type", "button"}, W.Prop{"title", title}, W.On{"click", tag}], [W.text(label)])

# The bar under a slide: back, where you are, on; and the whole deck.
def bar(+k: Nat, +n: Nat) -> W.Html:
  W.el("nav", [W.cls("bar")],
    [button("prev", "←", "Back (←)"),
     W.el("div", [W.cls("progress")], [W.el("span", [W.Prop{"style", "width:" ++ Nat.show(Nat.div(Nat.mul(100n, 1n+k), n)) ++ "%"}], [])]),
     W.el("span", [W.cls("count")], [W.text(Nat.show(1n+k) ++ " / " ++ Nat.show(n))]),
     button("next", "→", "Next (→ or space)"),
     button("whole", "All slides", "Every slide on one page (a)")])

def top.mode(w: Bool) -> W.Html:
  match w:
    case True{}:
      button("paged", "Present", "One slide at a time")
    case False{}:
      W.el("span", [W.cls("hint")], [W.text("← → space · a: all slides")])

def top(+whole: Bool) -> W.Html:
  W.el("header", [W.cls("top")],
    [W.el("a", [W.cls("brand"), W.Prop{"href", "#1"}], [W.text("directo · devops")]),
     top.mode(whole)])

def at.got(m: Maybe<&2, D.Slide>, +k: Nat, +n: Nat) -> W.Html:
  match m:
    case None{}:
      W.el("main", [], [])
    case Some{s}:
      W.el("main", [W.cls("paged")], [D.slide(k, s, [])])

# The slide at k, or nothing when there is none.
def at(ss: List<&2, D.Slide>, +k: Nat, +n: Nat) -> W.Html:
  at.got(List.get(&2, D.Slide, ss, k), k, n)

# The whole deck: a list of its slides, then each, with a button to present
# from there.
def toc(ss: List<&2, D.Slide>, +k: Nat) -> List<&2, W.Html>:
  match ss:
    case Nil{}:
      Nil{}
    case Con{s, rest}:
      W.el("li", [], [W.el("button", [W.Prop{"type", "button"}, W.On{"click", "go:" ++ Nat.show(k)}],
        [W.el("span", [W.cls("no")], [W.text(D.num(1n+k))]), W.text(D.title(s))])]) <> toc(rest, 1n+k)

def all(ss: List<&2, D.Slide>, +k: Nat) -> List<&2, W.Html>:
  match ss:
    case Nil{}:
      Nil{}
    case Con{s, rest}:
      D.slide(k, s, [W.el("p", [W.cls("from")], [button("go:" ++ Nat.show(k), "Present from here", "Show this slide alone")])])
        <> all(rest, 1n+k)

def whole(ss: List<&2, D.Slide>) -> W.Html:
  W.el("main", [W.cls("whole")],
    W.el("nav", [W.cls("toc")], [W.el("h2", [], [W.text("Slides")]), W.el("ol", [], toc(ss, 0n))])
    <> all(Dk.deck(), 0n))

def body(+w: Bool, +k: Nat, +n: Nat) -> List<&2, W.Html>:
  match w:
    case True{}:
      [top(True{}), whole(Dk.deck())]
    case False{}:
      [top(False{}), at(Dk.deck(), k, n), bar(k, n)]

def mode(+w: Bool) -> String:
  Bool.pick(String, w, "deck whole", "deck paged")

def view(v: N.View) -> W.Html:
  match v:
    case N.View{p, +w}:
      W.el("div", W.Prop{"id", "deck"} <> W.Prop{"tabindex", "0"} <> W.cls(mode(w)) <> keys.attrs(keys.list(w)),
        body(w, N.index(p), N.count(p)))

# What an input asks.
def msg(+tag: String, +v: String) -> N.Msg:
  Bool.pick(N.Msg, String.eq(tag, "route"), N.route(v),
  Bool.pick(N.Msg, String.starts_with(tag, "key:"), N.key(String.drop(tag, 4n)),
    N.tag(tag)))

# After a move, the address that shows the new view (none when it is the
# same), the page back at its top, and the keys to the deck (a button
# that was clicked may be gone).
def moved.fx(same: Bool, +h: String) -> List<&2, W.Effect>:
  match same:
    case True{}:
      []
    case False{}:
      [W.Navigate{h}, W.Host{"", "top", ""}, W.Focus{"deck"}]

def moved(+v: N.View, +m: N.Msg) -> N.View & List<&2, W.Effect>:
  +v2 = N.step(v, m)
  (v2, moved.fx(String.eq(N.here(v), N.here(v2)), N.here(v2)))

# An address that changed (back, forward, a link) is followed with no new
# address of our own; the deck keeps the keys.
def routed(+v: N.View, +m: N.Msg) -> N.View & List<&2, W.Effect>:
  (N.step(v, m), [W.Focus{"deck"}])

def update.go(+v: N.View, start: Bool, route: Bool, +tag: String, +s: String) -> N.View & List<&2, W.Effect>:
  match start route:
    case True{} _:
      (v, [W.Route{"route"}, W.Focus{"deck"}])
    case False{} True{}:
      routed(v, msg(tag, s))
    case False{} False{}:
      moved(v, msg(tag, s))

def update(v: N.View, i: W.Input) -> N.View & List<&2, W.Effect>:
  match i:
    case W.Input{at, +tag, +s}:
      update.go(v, String.eq(tag, "start"), String.eq(tag, "route"), tag, s)

def step(v: N.View, i: W.Input) -> N.View & W.Out:
  W.app.step(~N.View, ~update, ~view, v, i)
