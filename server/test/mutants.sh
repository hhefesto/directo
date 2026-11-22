#!/usr/bin/env bash
# PROOF.bend against mutants: each a small wrong change to the backend, made
# in a copy (in a temp dir, beside links to the bend-* checkouts); `bend
# PROOF.bend --verdict` must fail on each (KILLED), and pass on the code as
# it is. Two changes the laws allow are kept as such (ALLOWED): a state's or
# a label's text renamed consistently still reads back (compare.sh's tables
# catch those, against the Haskell backend).
#
#   server/test/mutants.sh     (bend, and lean for --verdict, from PATH;
#                               BEND overrides)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
bend=${BEND:-bend}
T=$(mktemp -d "${TMPDIR:-/tmp}/directo-mutants.XXXXXX")
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/d"
for r in "$repo"/../bend-*; do ln -s "$(realpath "$r")" "$T/$(basename "$r")"; done
cp -r "$repo/server" "$repo/shared" "$T/d/"
killed=0 lived=0
# FILE (server/ or shared/), SED (-z -E: the file as one text), WHAT, WANT (KILLED or ALLOWED)
mut() {
  cp "$repo/server/Db.bend" "$T/d/server/Db.bend"; cp "$repo/shared/Types.bend" "$T/d/shared/Types.bend"
  sed -z -E -i "$2" "$T/d/$1"
  if cmp -s "$T/d/$1" "$repo/$1"; then echo "NOT APPLIED: $3"; lived=$((lived + 1)); return; fi
  if (cd "$T/d/server" && "$bend" PROOF.bend --verdict 2>&1 | grep -q 'ALL PROOFS CHECK'); then got=ALLOWED; else got=KILLED; fi
  echo "$got: $3"
  if [ "$got" = "$4" ]; then killed=$((killed + 1)); else lived=$((lived + 1)); fi
}
mut server/Db.bend 's/db.Move\{T.ty.Shipped\{\}, T.ty.Completed\{\}\}\]/db.Move{T.ty.Shipped{}, T.ty.Completed{}}, db.Move{T.ty.Shipped{}, T.ty.Paid{}}]/' "a move back (Shipped to Paid)" KILLED
mut server/Db.bend 's/\n      5n\n/\n      1n\n/' "cancelled ranked low" KILLED
mut server/Db.bend 's/      Nat.add\(db.line.grams\(l\), db.grams\(rest\)\)/      Nat.add(db.line.grams(l), Nat.add(db.grams(rest), 1n))/' "a gram too many per line" KILLED
mut server/Db.bend 's/    case Nil\{\}:\n      Fail\{db.Empty\{\}\}/    case Nil{}:\n      Done{[]}/' "an empty cart taken" KILLED
mut shared/Types.bend 's/(case ty.Shipped\{\}:\n      )"shipped"/\1"paid"/' "two states stored as one text" KILLED
mut shared/Types.bend 's/(case ty.AiresAcondicionados\{\}:\n      )"Aires Acondicionados"/\1"Cocina"/' "a label another's name" KILLED
mut shared/Types.bend 's/(case ty.Otros\{\}:\n      )"Otros"/\1"Extractores"/' "a name another's" KILLED
mut shared/Types.bend 's/      "pending_payment"/      "pending"/' "a state's text renamed (it reads back)" ALLOWED
mut shared/Types.bend 's/      "Motores y Bombas"/      "Motores and Bombas"/' "a label renamed (it reads back)" ALLOWED
cp "$repo/server/Db.bend" "$T/d/server/Db.bend"; cp "$repo/shared/Types.bend" "$T/d/shared/Types.bend"
if (cd "$T/d/server" && "$bend" PROOF.bend --verdict 2>&1 | grep -q 'ALL PROOFS CHECK'); then echo "the code as it is: ALL PROOFS CHECK"; else echo "the code as it is: FAILS"; lived=$((lived + 1)); fi
echo "$killed as wanted, $lived not"
[ "$lived" -eq 0 ]
