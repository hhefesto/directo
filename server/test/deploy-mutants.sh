#!/usr/bin/env bash
# The laws of server/DEPLOY.bend catch each of these mistakes in
# server/Deploy.bend: each mutant is Deploy.bend with one change, and
# `bend DEPLOY_PROOF.bend --verdict` must refuse it (SOME PROOFS FAIL). A
# mutant whose change does not apply (Deploy.bend changed under it) fails
# too. Run from the repository's root, bend and lean in PATH.
set -u
cd server
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
missed=0

mutant() {
  name=$1 expr=$2
  cp Deploy.bend DEPLOY.bend DEPLOY_PROOF.bend "$t/"
  perl -0pi -e "$expr" "$t/Deploy.bend"
  if cmp -s Deploy.bend "$t/Deploy.bend"; then
    echo "$name: NOT APPLIED"; missed=$((missed + 1)); return
  fi
  out=$(cd "$t" && bend DEPLOY_PROOF.bend --verdict 2>&1 | grep -v '^Hint')
  if grep -q 'SOME PROOFS FAIL' <<< "$out"; then
    echo "$name: caught ($(grep -o 'Laws\.[a-z_0-9]*' <<< "$out" | sort -u | tr '\n' ' '))"
  else
    echo "$name: MISSED"; missed=$((missed + 1))
  fi
}

# the roll
mutant "restarts B even when only B answers" 's/Roll\.b_first\(au \|\| Bool\.not\(bu\)\)/Roll.b_first(True{})/'
mutant "restarts while a restarted one is still down" 's/Roll\.pick\(Roll\.coming\(a\) \|\| Roll\.coming\(b\), a, b\)/Roll.pick(False{}, a, b)/'
mutant "restarts B again, A stale" 's/case Inst\{au, False\{\}\} Inst\{bu, True\{\}\}:\n      RestartA\{\}/case Inst{au, False{}} Inst{bu, True{}}:\n      RestartB{}/'
mutant "done with A stale" 's/case Inst\{au, False\{\}\} Inst\{bu, True\{\}\}:\n      RestartA\{\}/case Inst{au, False{}} Inst{bu, True{}}:\n      Rolled{}/'
mutant "waits forever" 's/    case Inst\{au, True\{\}\} Inst\{bu, True\{\}\}:\n      Rolled\{\}/    case Inst{au, True{}} Inst{bu, True{}}:\n      Await{}/'
# the gate
mutant "a dropped column let through" 's/"drop column", //'
mutant "NOT NULL let through" 's/"set not null", //'
mutant "comments read" 's/String\.starts_with\(SCon\{h, t\}, "--"\)/False{}/'
mutant "old migrations counted as new" 's/Gate\.new\.put\(n, Gate\.new\(rest, olds\), Gate\.elem\(n, olds\)\)/Gate.new.put(n, Gate.new(rest, olds), False{})/'
mutant "a default ignored" 's/ && Bool\.not\(String\.contains\(s, "default"\)\)//'
mutant "announcements ignored" 's/    case True\{\}:\n      \[\]\n    case False\{\}:\n      Gate\.refused\(name, text\)/    case True{}:\n      Gate.refused(name, text)\n    case False{}:\n      Gate.refused(name, text)/'

if [ "$missed" -ne 0 ]; then echo "$missed mutants missed"; exit 1; fi
echo "every mutant caught"
