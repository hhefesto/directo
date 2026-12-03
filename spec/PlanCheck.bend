# A saved OpenTofu plan deletes nothing that is kept: the addresses it
# deletes or replaces (PlanFacts.bend, from `tofu show -json`) share none
# with the addresses marked prevent_destroy.  LAWS.bend's plan_safe is the
# same promise about the model of planning; this is the check on the plan
# OpenTofu actually made.  `nix run .#tf -- lab plan` runs it on every plan,
# and `apply` refuses a plan it has not passed.

import Base
import ./Model.bend as M
import ./PlanFacts.bend as P

def main() -> {M.Nm.tag("plan: deletes a kept resource: ", M.Nm.inter(P.deletes(), P.keeps())) == [] : List<&2, String>}:
  {==}
