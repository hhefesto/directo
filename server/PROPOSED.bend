# Laws proposed for the backend, for the human to move into a LAWS.bend (or
# reword or drop): PROOF.bend proves them. Each says a pure part of the
# backend does what it means (README.md, "What it means").

import Base
import ./Db.bend as D
import ../shared/Types.bend as T

# What the database and the JSON hold reads back
# ----------------------------------------------
#
# A state is stored as its text (orderStatusToText) and read back by
# orderStatusFromText; a category is stored and sent as its constructor's
# name and read back by name (the JSON) or by name or label (the store's
# text). Each, written then read, is the value written: no state or
# category is lost or taken for another on its way through the database or
# the wire.

law st_db:
  for +s: T.ty.St
  {T.ty.st.of.db(T.ty.st.db(s)) == s : T.ty.St}

law st_json:
  for +s: T.ty.St
  {T.ty.st.of.json(T.ty.st.name(s)) == Some{s} : Maybe<&2, T.ty.St>}

law cat_db:
  for +c: T.ty.Cat
  {T.ty.cat.of.db(T.ty.cat.name(c)) == c : T.ty.Cat}

law cat_json:
  for +c: T.ty.Cat
  {T.ty.cat.of.json(T.ty.cat.name(c)) == Some{c} : Maybe<&2, T.ty.Cat>}

law cat_label:
  for +c: T.ty.Cat
  {T.ty.cat.read(T.ty.cat.label(c)) == Some{c} : Maybe<&2, T.ty.Cat>}

# An order's states
# -----------------
#
# What may happen to an order is a relation on its states, legalTransitions
# (`db.legal`). Every legal move goes forward on the order's way
# (`db.rank`): so an order never comes back to a state it left, makes at
# most five moves, and enters Paid (where its stock is taken) at most once.
# A completed or cancelled order moves no more.

law legal_forward:
  for +a: T.ty.St
  for +b: T.ty.St
  {(Bool.not(D.db.legal(a, b)) || Nat.is_lt(D.db.rank(a), D.db.rank(b))) == True{} : Bool}

law legal_completed:
  for +b: T.ty.St
  {D.db.legal(T.ty.Completed{}, b) == False{} : Bool}

law legal_cancelled:
  for +b: T.ty.St
  {D.db.legal(T.ty.Cancelled{}, b) == False{} : Bool}

# The guía DHL
# ------------
#
# The weight declared to DHL is the sum of its lines' (each its weight, or
# 500 g when none was recorded, times its quantity): a sheet's lines split
# anywhere weigh what their two parts weigh together, so no line is counted
# twice or lost.

law grams_append:
  for +ls: List<&2, T.ty.Line>
  for +ms: List<&2, T.ty.Line>
  {D.db.grams(List.append(&2, T.ty.Line, ls, ms)) == Nat.add(D.db.grams(ls), D.db.grams(ms)) : Nat}

# A cart
# ------
#
# An empty cart is refused, whatever the products (createOrder's EmptyCart,
# checked before anything is read).

law cart_empty:
  for +ps: List<&2, T.ty.Product>
  {D.db.cart.check([], ps) == Fail{D.db.Empty{}} : Result<&2, &2, D.db.Why, List<&2, D.db.Got>>}
