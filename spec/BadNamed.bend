# The rules catch what they are for, and say so: on infra/default.nix's bad
# facts (xty, production, in OpenTofu and deploy-rs; olimpo and xty on one
# address; directo's record off its address; xty an undeclared OpenTofu
# host; both backup copies on xty, as primaries, and no mirror) the failures
# are exactly these, in M.Check.all's order.

import Base
import ./Model.bend as M
import ./Facts.bend as F

def main() -> {M.Check.run(M.Check.all(), F.facts()) == [
    "scope: production host in tofu, deploy or ci: xty",
    "scope: production host in tofu, deploy or ci: xty",
    "topology: address used twice: 192.0.2.10",
    "topology: DNS record off its host's address: directo.hhefesto.dev",
    "topology: tofu has undeclared host: xty",
    "backups: copy on a production host: xty",
    "backups: copy on a production host: xty",
    "backups: two copies on one host: xty",
    "backups: no copy that is the mirror"
  ] : List<&2, String>}:
  {==}
