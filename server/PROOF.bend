# The proofs of PROPOSED.bend. Nothing here is trusted: `bend PROOF.bend`
# checks every def, `--verdict` rechecks them with BendTT's kernel.

import Base
import ./Db.bend as D
import ../shared/Types.bend as T
import ./PROPOSED.bend as Proposed

# Read back: each state and category, one by one (what is written, read,
# computes to the value)

def Proposed.st_db(s):
  match s:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def Proposed.st_json(s):
  match s:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def Proposed.cat_db(c):
  match c:
    case T.ty.Lavadoras{}:
      {==}
    case T.ty.Secadoras{}:
      {==}
    case T.ty.Refrigeradores{}:
      {==}
    case T.ty.Licuadoras{}:
      {==}
    case T.ty.Cocina{}:
      {==}
    case T.ty.AiresAcondicionados{}:
      {==}
    case T.ty.Extractores{}:
      {==}
    case T.ty.MotoresYBombas{}:
      {==}
    case T.ty.Otros{}:
      {==}

def Proposed.cat_json(c):
  match c:
    case T.ty.Lavadoras{}:
      {==}
    case T.ty.Secadoras{}:
      {==}
    case T.ty.Refrigeradores{}:
      {==}
    case T.ty.Licuadoras{}:
      {==}
    case T.ty.Cocina{}:
      {==}
    case T.ty.AiresAcondicionados{}:
      {==}
    case T.ty.Extractores{}:
      {==}
    case T.ty.MotoresYBombas{}:
      {==}
    case T.ty.Otros{}:
      {==}

def Proposed.cat_label(c):
  match c:
    case T.ty.Lavadoras{}:
      {==}
    case T.ty.Secadoras{}:
      {==}
    case T.ty.Refrigeradores{}:
      {==}
    case T.ty.Licuadoras{}:
      {==}
    case T.ty.Cocina{}:
      {==}
    case T.ty.AiresAcondicionados{}:
      {==}
    case T.ty.Extractores{}:
      {==}
    case T.ty.MotoresYBombas{}:
      {==}
    case T.ty.Otros{}:
      {==}

# An order's states: every pair of states, one by one

def legal_forward.Created(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.Created{}, b)) || Nat.is_lt(D.db.rank(T.ty.Created{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def legal_forward.PendingPayment(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.PendingPayment{}, b)) || Nat.is_lt(D.db.rank(T.ty.PendingPayment{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def legal_forward.Paid(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.Paid{}, b)) || Nat.is_lt(D.db.rank(T.ty.Paid{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def legal_forward.Shipped(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.Shipped{}, b)) || Nat.is_lt(D.db.rank(T.ty.Shipped{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def legal_forward.Completed(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.Completed{}, b)) || Nat.is_lt(D.db.rank(T.ty.Completed{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def legal_forward.Cancelled(+b: T.ty.St) -> {(Bool.not(D.db.legal(T.ty.Cancelled{}, b)) || Nat.is_lt(D.db.rank(T.ty.Cancelled{}), D.db.rank(b))) == True{} : Bool}:
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def Proposed.legal_forward(a, b):
  match a:
    case T.ty.Created{}:
      legal_forward.Created(b)
    case T.ty.PendingPayment{}:
      legal_forward.PendingPayment(b)
    case T.ty.Paid{}:
      legal_forward.Paid(b)
    case T.ty.Shipped{}:
      legal_forward.Shipped(b)
    case T.ty.Completed{}:
      legal_forward.Completed(b)
    case T.ty.Cancelled{}:
      legal_forward.Cancelled(b)

def Proposed.legal_completed(b):
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

def Proposed.legal_cancelled(b):
  match b:
    case T.ty.Created{}:
      {==}
    case T.ty.PendingPayment{}:
      {==}
    case T.ty.Paid{}:
      {==}
    case T.ty.Shipped{}:
      {==}
    case T.ty.Completed{}:
      {==}
    case T.ty.Cancelled{}:
      {==}

# The guía: by induction on the first part, with addition's associativity

law nat_add_assoc:
  for a: Nat
  for -b: Nat
  for -c: Nat
  {Nat.add(Nat.add(a, b), c) == Nat.add(a, Nat.add(b, c)) : Nat}

def nat_add_assoc(a, b, c):
  match a:
    case 0n:
      {==}
    case 1n+p:
      %nat_add_assoc(p, b, c) : {1n+Nat.add(Nat.add(p, b), c) == 1n+_ : Nat}
      {==}

def Proposed.grams_append(ls, ms):
  match ls:
    case Nil{}:
      {==}
    case Con{+l, +t}:
      %Equal.sym(Nat, D.db.grams(List.append(&2, T.ty.Line, t, ms)), Nat.add(D.db.grams(t), D.db.grams(ms)), Proposed.grams_append(t, ms))
        : {Nat.add(D.db.line.grams(l), _) == Nat.add(Nat.add(D.db.line.grams(l), D.db.grams(t)), D.db.grams(ms)) : Nat}
      Equal.sym(Nat, Nat.add(Nat.add(D.db.line.grams(l), D.db.grams(t)), D.db.grams(ms)), Nat.add(D.db.line.grams(l), Nat.add(D.db.grams(t), D.db.grams(ms))),
        nat_add_assoc(D.db.line.grams(l), D.db.grams(t), D.db.grams(ms)))

# A cart: by computation

def Proposed.cart_empty(ps):
  {==}
