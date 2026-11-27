# What the site's logic does. PROOF.bend proves each law; a law that turns
# out false is reported, not reworded.

import Base
import ./Nav.bend as N
import ./Doc.bend as D
import ./Deck.bend as Dk

# Moving keeps the number of pages
# --------------------------------

law next_count:
  for p: N.Pos
  {N.count(N.next(p)) == N.count(p) : Nat}

law prev_count:
  for p: N.Pos
  {N.count(N.prev(p)) == N.count(p) : Nat}

law first_count:
  for p: N.Pos
  {N.count(N.first(p)) == N.count(p) : Nat}

law last_count:
  for p: N.Pos
  {N.count(N.last(p)) == N.count(p) : Nat}

law walk_count:
  for k: Nat
  for +p: N.Pos
  {N.count(N.walk(k, p)) == N.count(p) : Nat}

law go_count:
  for +p: N.Pos
  for k: Nat
  {N.count(N.go(p, k)) == N.count(p) : Nat}

law move_count:
  for p: N.Pos
  for m: N.Msg
  {N.count(N.move(p, m)) == N.count(p) : Nat}

# Next and back
# -------------

# Short of the last page, next then back is where you were.
law next_prev:
  for l: Nat
  for r: Nat
  {N.prev(N.next(N.Pos{l, 1n+r})) == N.Pos{l, 1n+r} : N.Pos}

# Past the first page, back then next is where you were.
law prev_next:
  for l: Nat
  for r: Nat
  {N.next(N.prev(N.Pos{1n+l, r})) == N.Pos{1n+l, r} : N.Pos}

law next_end:
  for l: Nat
  {N.next(N.Pos{l, 0n}) == N.Pos{l, 0n} : N.Pos}

law prev_start:
  for r: Nat
  {N.prev(N.Pos{0n, r}) == N.Pos{0n, r} : N.Pos}

law first_index:
  for p: N.Pos
  {N.index(N.first(p)) == 0n : Nat}

# The last page has none after it.
law last_after:
  for p: N.Pos
  {N.next(N.last(p)) == N.last(p) : N.Pos}

# Going to a page
# ---------------

# k pages on, with at least k after you, puts k more before you.
law walk_lands:
  for +k: Nat
  for +l: Nat
  for +r: Nat
  {N.walk(k, N.Pos{l, Nat.add(k, r)}) == N.Pos{Nat.add(k, l), r} : N.Pos}

# Going to page k of a deck that has it shows page k, from wherever you are.
law go_lands:
  for +k: Nat
  for +r: Nat
  for l0: Nat
  for r0: Nat
  for e: {Nat.add(l0, r0) == Nat.add(k, r) : Nat}
  {N.go(N.Pos{l0, r0}, k) == N.Pos{k, r} : N.Pos}

# Going to a page shows it alone; "all" shows every page; a key flips back.
law go_paged:
  for w: Bool
  for k: Nat
  {N.whole(w, N.Go{k}) == False{} : Bool}

law flip_flip:
  for w: Bool
  {N.whole(N.whole(w, N.Flip{}), N.Flip{}) == w : Bool}

# Keys and addresses
# ------------------

law keys:
  {[N.key("ArrowRight"), N.key("ArrowLeft"), N.key(" "), N.key("PageUp"), N.key("Home"), N.key("End"), N.key("a"), N.key("x")]
     == [N.Next{}, N.Prev{}, N.Next{}, N.Prev{}, N.First{}, N.Last{}, N.Flip{}, N.Stay{}] : List<&2, N.Msg>}

law routes:
  {[N.route("/"), N.route("/#all"), N.route("/#1"), N.route("/#7"), N.route("/#0"), N.route("/#x"), N.route("https://directo-devops.hhefesto.dev/#12")]
     == [N.Go{0n}, N.Whole{}, N.Go{0n}, N.Go{6n}, N.Go{0n}, N.Go{0n}, N.Go{11n}] : List<&2, N.Msg>}

# Every page's own address leads back to it (for as many pages as the deck has).
law addr_route:
  {N.addr_back(List.length(&2, D.Slide, Dk.deck())) == True{} : Bool}

# The deck
# --------

# Every claim on a slide names where it comes from, and every table, card
# and chart too (every bar under a chart heading that names its source).
law sourced:
  {D.sourced(Dk.deck()) == True{} : Bool}

# Every animation can be drawn: its bands and stops fit its grid, no two
# stops share a place, every hop joins two different stops that exist, no
# two hops join the same two, and no two animations share a name (a name is
# an animation's clock).
law drawn:
  {D.drawn(Dk.deck()) == True{} : Bool}
