import Base
import ../shared/Types.bend as T

# AdminTypes: what the admin's state is made of besides the API's types.
#
# Every def is prefixed `ak.` (a program's defs share one namespace).

# An orders board (admin/Main.hs's ordersBoard: a table and the detail of
# the order picked): the order picked, its detail as last read, the waybill
# typed for it, and its guía DHL once asked for. A detail read anew starts
# with no waybill typed and no guía (orderDetail is built again).
type ak.Board is Data:
  ak.Board{+sel: Maybe<&2, Nat>, +detail: Maybe<&2, T.ty.Detail>, +waybill: String, +guia: Maybe<&2, T.ty.Guia>}

def ak.board() -> ak.Board:
  ak.Board{None{}, None{}, "", None{}}

def ak.board.sel(b: ak.Board) -> Maybe<&2, Nat>:
  match b:
    case ak.Board{s, d, w, g}:
      s

def ak.board.detail(b: ak.Board) -> Maybe<&2, T.ty.Detail>:
  match b:
    case ak.Board{s, d, w, g}:
      d

def ak.board.waybill(b: ak.Board) -> String:
  match b:
    case ak.Board{s, d, w, g}:
      w

def ak.board.guia(b: ak.Board) -> Maybe<&2, T.ty.Guia>:
  match b:
    case ak.Board{s, d, w, g}:
      g

# a row picked: the detail still the last one until the new one is read
def ak.board.pick(b: ak.Board, +i: Nat) -> ak.Board:
  match b:
    case ak.Board{s, d, w, g}:
      ak.Board{Some{i}, d, w, g}

def ak.board.read(b: ak.Board, m: Maybe<&2, T.ty.Detail>) -> ak.Board:
  match b:
    case ak.Board{s, d, w, g}:
      ak.Board{s, m, "", None{}}

def ak.board.typed(b: ak.Board, +v: String) -> ak.Board:
  match b:
    case ak.Board{s, d, w, g}:
      ak.Board{s, d, v, g}

def ak.board.sheet(b: ak.Board, m: Maybe<&2, T.ty.Guia>) -> ak.Board:
  match b:
    case ak.Board{s, d, w, g}:
      ak.Board{s, d, w, m}

# The product form (productForm): what each field holds, as typed
type ak.Form is Data:
  ak.Form{+sku: String, +slug: String, +name: String, +brand: String, +cat: String, +price: String, +stock: String,
    +weight: String, +image: String, +active: Bool}
