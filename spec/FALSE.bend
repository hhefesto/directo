# A law that is false on purpose: the spec check must report it.  If
# `bend FALSE.bend --verdict` ever prints ALL PROOFS CHECK, the check could
# pass on anything, and infra/default.nix's spec-must-fail check fails.

import Base
import ./Model.bend as M

# "a dropped key still counts as surviving": live has k1, new is empty
law dropped_key_survives:
  {M.Acc.subset(["k1"], []) == True{} : Bool}

def dropped_key_survives():
  {==}
