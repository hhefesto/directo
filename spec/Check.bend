# The flake's facts pass every pre-deploy check: the list of failures of
# M.Check.all on them, computed by the checker and again by the BendTT
# kernel, is empty.  When a rule fails, bend prints the list it computed
# (each failure names the rule and the host), so the failure says what broke.
#
# Facts.bend is generated (infra/facts.nix); `nix build .#checks.x86_64-linux.facts`
# checks this file against the flake's facts.

import Base
import ./Model.bend as M
import ./Facts.bend as F

def main() -> {M.Check.run(M.Check.all(), F.facts()) == [] : List<&2, String>}:
  {==}
