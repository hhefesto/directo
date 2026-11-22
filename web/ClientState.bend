import Base
import ../shared/Types.bend as T
import ./ClientTypes.bend as K

# Written by ClientGen.bend: the page's state, its first value, and a getter
# and a setter for each field (every def is prefixed `cs.`).

type cs.S is Data:
  cs.S{+view: K.ck.V, +start: K.ck.V, +products: List<&2, T.ty.Product>, +user: Maybe<&2, T.ty.User>, +auths: List<&2, String>, +pays: List<&2, String>, +cart: List<&2, K.ck.Ln>, +search: String, +cat: Maybe<&2, T.ty.Cat>, +qty: Nat, +cName: String, +cEmail: String, +cPhone: String, +cMsg: String, +cBusy: Bool, +cNoteCls: String, +cNote: String, +oName: String, +oEmail: String, +oPhone: String, +oCalle: String, +oNum: String, +oCol: String, +oCp: String, +oCiu: String, +oEst: String, +oRef: String, +pick: Maybe<&2, String>, +oBusy: Bool, +oErr: String, +conf: String, +mine: List<&2, T.ty.Summary>, +status: Maybe<&2, T.ty.St>}

def cs.init() -> cs.S:
  cs.S{K.ck.VInicio{}, K.ck.VInicio{}, [], None{}, [], [], [], "", None{}, 1n, "", "", "", "", False{}, "", "", "", "", "", "", "", "", "", "", "", "", None{}, False{}, "", "", [], None{}}

def cs.view(+s: cs.S) -> K.ck.V:
  match s:
    case cs.S{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.view.to(+s: cs.S, +v: K.ck.V) -> cs.S:
  match s:
    case cs.S{old, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{v, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.start(+s: cs.S) -> K.ck.V:
  match s:
    case cs.S{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.start.to(+s: cs.S, +v: K.ck.V) -> cs.S:
  match s:
    case cs.S{f0, old, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, v, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.products(+s: cs.S) -> List<&2, T.ty.Product>:
  match s:
    case cs.S{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.products.to(+s: cs.S, +v: List<&2, T.ty.Product>) -> cs.S:
  match s:
    case cs.S{f0, f1, old, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, v, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.user(+s: cs.S) -> Maybe<&2, T.ty.User>:
  match s:
    case cs.S{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.user.to(+s: cs.S, +v: Maybe<&2, T.ty.User>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, old, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, v, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.auths(+s: cs.S) -> List<&2, String>:
  match s:
    case cs.S{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.auths.to(+s: cs.S, +v: List<&2, String>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, old, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, v, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.pays(+s: cs.S) -> List<&2, String>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.pays.to(+s: cs.S, +v: List<&2, String>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, old, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, v, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cart(+s: cs.S) -> List<&2, K.ck.Ln>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cart.to(+s: cs.S, +v: List<&2, K.ck.Ln>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, old, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, v, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.search(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.search.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, old, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, v, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cat(+s: cs.S) -> Maybe<&2, T.ty.Cat>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cat.to(+s: cs.S, +v: Maybe<&2, T.ty.Cat>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, old, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, v, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.qty(+s: cs.S) -> Nat:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.qty.to(+s: cs.S, +v: Nat) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, old, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, v, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cName(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cName.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, old, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, v, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cEmail(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cEmail.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, old, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, v, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cPhone(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cPhone.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, old, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, v, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cMsg(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cMsg.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, old, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, v, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cBusy(+s: cs.S) -> Bool:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, v, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cBusy.to(+s: cs.S, +v: Bool) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, old, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, v, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cNoteCls(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, v, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cNoteCls.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, old, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, v, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.cNote(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, v, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.cNote.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, old, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, v, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oName(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, v, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oName.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, old, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, v, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oEmail(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, v, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oEmail.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, old, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, v, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oPhone(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, v, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oPhone.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, old, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, v, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oCalle(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, v, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oCalle.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, old, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, v, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oNum(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, v, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oNum.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, old, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, v, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oCol(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, v, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oCol.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, old, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, v, f23, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oCp(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, v, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oCp.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, old, f24, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, v, f24, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oCiu(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, v, f25, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oCiu.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, old, f25, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, v, f25, f26, f27, f28, f29, f30, f31, f32}

def cs.oEst(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, v, f26, f27, f28, f29, f30, f31, f32}:
      v

def cs.oEst.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, old, f26, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, v, f26, f27, f28, f29, f30, f31, f32}

def cs.oRef(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, v, f27, f28, f29, f30, f31, f32}:
      v

def cs.oRef.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, old, f27, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, v, f27, f28, f29, f30, f31, f32}

def cs.pick(+s: cs.S) -> Maybe<&2, String>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, v, f28, f29, f30, f31, f32}:
      v

def cs.pick.to(+s: cs.S, +v: Maybe<&2, String>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, old, f28, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, v, f28, f29, f30, f31, f32}

def cs.oBusy(+s: cs.S) -> Bool:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, v, f29, f30, f31, f32}:
      v

def cs.oBusy.to(+s: cs.S, +v: Bool) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, old, f29, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, v, f29, f30, f31, f32}

def cs.oErr(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, v, f30, f31, f32}:
      v

def cs.oErr.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, old, f30, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, v, f30, f31, f32}

def cs.conf(+s: cs.S) -> String:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, v, f31, f32}:
      v

def cs.conf.to(+s: cs.S, +v: String) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, old, f31, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, v, f31, f32}

def cs.mine(+s: cs.S) -> List<&2, T.ty.Summary>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, v, f32}:
      v

def cs.mine.to(+s: cs.S, +v: List<&2, T.ty.Summary>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, old, f32}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, v, f32}

def cs.status(+s: cs.S) -> Maybe<&2, T.ty.St>:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, v}:
      v

def cs.status.to(+s: cs.S, +v: Maybe<&2, T.ty.St>) -> cs.S:
  match s:
    case cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, old}:
      cs.S{f0, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12, f13, f14, f15, f16, f17, f18, f19, f20, f21, f22, f23, f24, f25, f26, f27, f28, f29, f30, f31, v}
