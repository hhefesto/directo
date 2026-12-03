import Base
import ./bend-frp/Web.bend as W
import ./Nav.bend as N
import ./Deck.bend as Dk
import ./Doc.bend as D
import ./web/App.bend as A

# The whole deck as HTML (bend-frp's W.render), for the page to show before
# its script runs and for readers without one: the flake puts it inside
# web/index.html's root, and the page's script replaces it.
#
# It is A.view's one-page view, rendered a slide at a time and joined: one
# W.render of the whole page appends inside a single string as deep as the
# page is long, and with every law's code in it (slides 11-13) that
# overflowed the machine's stack.

def renders(hs: List<&2, W.Html>) -> List<&2, String>:
  match hs:
    case Nil{}:
      Nil{}
    case Con{h, rest}:
      W.render(h) <> renders(rest)

def page() -> List<&2, String>:
  List.append(&2, String,
    ["<div id=\"deck\" tabindex=\"0\" class=\"deck whole\">", W.render(A.top(True{})), "<main class=\"whole\">",
     W.render(W.el("nav", [W.cls("toc")], [W.el("h2", [], [W.text("Slides")]), W.el("ol", [], A.toc(Dk.deck(), 0n))]))],
    List.append(&2, String, renders(A.all(Dk.deck(), 0n)), ["</main></div>"]))

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(String.join(page(), ""))
