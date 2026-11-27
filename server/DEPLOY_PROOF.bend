# The proofs of DEPLOY.bend. Nothing here is trusted: `bend DEPLOY_PROOF.bend`
# checks every def, `--verdict` rechecks them with BendTT's kernel.
#
# The roll's laws are about two instances, each two Bools: every case is
# written out and computes (sixteen per law).

import Base
import ./Deploy.bend as D
import ./DEPLOY.bend as Laws

def Laws.roll_keeps_serving(a, b):
  match a b:
    case D.Inst{True{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, False{}}:
      {==}

def Laws.roll_one_at_a_time(a, b):
  match a b:
    case D.Inst{True{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, False{}}:
      {==}

def Laws.roll_no_restart_again(a, b):
  match a b:
    case D.Inst{True{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, False{}}:
      {==}

def Laws.roll_done_iff(a, b):
  match a b:
    case D.Inst{True{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, False{}}:
      {==}

def Laws.roll_converges(a, b):
  match a b:
    case D.Inst{True{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{True{}, False{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, True{}} D.Inst{False{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{True{}, False{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, True{}}:
      {==}
    case D.Inst{False{}, False{}} D.Inst{False{}, False{}}:
      {==}

def Laws.roll_moves(af, bf):
  match af bf:
    case True{} True{}:
      {==}
    case True{} False{}:
      {==}
    case False{} True{}:
      {==}
    case False{} False{}:
      {==}

# The gate
# --------

law L.keep_app:
  for b: Bool
  for -s: String
  for -r: List<&2, String>
  for -q: List<&2, String>
  {D.Gate.keep(b, s, D.Gate.app(r, q)) == D.Gate.app(D.Gate.keep(b, s, r), q) : List<&2, String>}

def L.keep_app(b, s, r, q):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.gate_app(xs, ys):
  match xs:
    case Nil{}:
      {==}
    case Con{h, t}:
      %L.keep_app(D.Gate.contract(h), h, D.Gate.bad(t), D.Gate.bad(ys)) : {D.Gate.keep(D.Gate.contract(h), h, D.Gate.bad(D.Gate.app(t, ys))) == _ : List<&2, String>}
      %Laws.gate_app(t, ys) : {D.Gate.keep(D.Gate.contract(h), h, D.Gate.bad(D.Gate.app(t, ys))) == D.Gate.keep(D.Gate.contract(h), h, _) : List<&2, String>}
      {==}

def Laws.gate_v007():
  {==}

def Laws.gate_add_column():
  {==}

def Laws.gate_set_not_null():
  {==}

def Laws.gate_not_null_default():
  {==}

def Laws.gate_comment():
  {==}

def Laws.gate_new():
  {==}

def Laws.gate_v007_announced():
  {==}

def Laws.gate_v007_unannounced():
  {==}
