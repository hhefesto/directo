import Base
import ./bend-frp/Web.bend as W
import ./Nav.bend as N
import ./Deck.bend as Dk
import ./web/App.bend as A

# The whole deck as HTML (bend-frp's W.render), for the page to show before
# its script runs and for readers without one: the flake puts it inside
# web/index.html's root, and the page's script replaces it.

def main() -> IO(Unit):
  do IO<Unit>:
    IO.print(W.render(A.view(N.View{N.start(Dk.last()), True{}})))
