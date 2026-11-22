import Base
import ../shared/Types.bend as T
import ./AdminTypes.bend as K

# Written by AdminGen.bend: the page's state, its first value, and a getter
# and a setter for each field (every def is prefixed `as.`).

type as.S is Data:
  as.S{+screen: Nat, +pw: String, +loginErr: String, +tab: Nat, +dash: List<&2, T.ty.Summary>, +bD: K.ak.Board, +orders: List<&2, T.ty.Summary>, +filter: String, +bP: K.ak.Board, +products: List<&2, T.ty.Product>, +edit: Maybe<&2, T.ty.Product>, +form: K.ak.Form, +pErr: String, +customers: List<&2, T.ty.Customer>, +cust: Maybe<&2, T.ty.Customer>, +history: List<&2, T.ty.Summary>, +bC: K.ak.Board, +messages: List<&2, T.ty.Message>}

def as.init() -> as.S:
  as.S{0n, "", "", 0n, [], K.ak.board(), [], "todos", K.ak.board(), [], None{}, K.ak.Form{"", "", "", "", "Otros", "", "0", "", "", True{}}, "", [], None{}, [], K.ak.board(), []}

def as.screen(+s: as.S) -> Nat:
  match s:
    case as.S{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.screen.to(+s: as.S, +v: Nat) -> as.S:
  match s:
    case as.S{old, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.pw(+s: as.S) -> String:
  match s:
    case as.S{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.pw.to(+s: as.S, +v: String) -> as.S:
  match s:
    case as.S{f0, old, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.loginErr(+s: as.S) -> String:
  match s:
    case as.S{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.loginErr.to(+s: as.S, +v: String) -> as.S:
  match s:
    case as.S{f0, f1, old, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.tab(+s: as.S) -> Nat:
  match s:
    case as.S{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.tab.to(+s: as.S, +v: Nat) -> as.S:
  match s:
    case as.S{f0, f1, f2, old, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.dash(+s: as.S) -> List<&2, T.ty.Summary>:
  match s:
    case as.S{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.dash.to(+s: as.S, +v: List<&2, T.ty.Summary>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, old, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.bD(+s: as.S) -> K.ak.Board:
  match s:
    case as.S{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.bD.to(+s: as.S, +v: K.ak.Board) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, old, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.orders(+s: as.S) -> List<&2, T.ty.Summary>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.orders.to(+s: as.S, +v: List<&2, T.ty.Summary>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, old, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.filter(+s: as.S) -> String:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.filter.to(+s: as.S, +v: String) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, old, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.bP(+s: as.S) -> K.ak.Board:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.bP.to(+s: as.S, +v: K.ak.Board) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, old, f9, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12, f13, f14, f15, f16, f17}

def as.products(+s: as.S) -> List<&2, T.ty.Product>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.products.to(+s: as.S, +v: List<&2, T.ty.Product>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, old, f10, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12, f13, f14, f15, f16, f17}

def as.edit(+s: as.S) -> Maybe<&2, T.ty.Product>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12, f13, f14, f15, f16, f17}:
      v

def as.edit.to(+s: as.S, +v: Maybe<&2, T.ty.Product>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, old, f11, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12, f13, f14, f15, f16, f17}

def as.form(+s: as.S) -> K.ak.Form:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13, f14, f15, f16, f17}:
      v

def as.form.to(+s: as.S, +v: K.ak.Form) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, old, f12, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13, f14, f15, f16, f17}

def as.pErr(+s: as.S) -> String:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v, f13, f14, f15, f16, f17}:
      v

def as.pErr.to(+s: as.S, +v: String) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, old, f13, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v, f13, f14, f15, f16, f17}

def as.customers(+s: as.S) -> List<&2, T.ty.Customer>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v, f14, f15, f16, f17}:
      v

def as.customers.to(+s: as.S, +v: List<&2, T.ty.Customer>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, old, f14, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v, f14, f15, f16, f17}

def as.cust(+s: as.S) -> Maybe<&2, T.ty.Customer>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, v, f15, f16, f17}:
      v

def as.cust.to(+s: as.S, +v: Maybe<&2, T.ty.Customer>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, old, f15, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, v, f15, f16, f17}

def as.history(+s: as.S) -> List<&2, T.ty.Summary>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, v, f16, f17}:
      v

def as.history.to(+s: as.S, +v: List<&2, T.ty.Summary>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, old, f16, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, v, f16, f17}

def as.bC(+s: as.S) -> K.ak.Board:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, v, f17}:
      v

def as.bC.to(+s: as.S, +v: K.ak.Board) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, old, f17}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, v, f17}

def as.messages(+s: as.S) -> List<&2, T.ty.Message>:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, v}:
      v

def as.messages.to(+s: as.S, +v: List<&2, T.ty.Message>) -> as.S:
  match s:
    case as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, old}:
      as.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, v}
