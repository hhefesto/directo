#!/usr/bin/env bash
# The Bend directo-migrate against the Haskell one (backend/app/Migrate.hs,
# postgresql-simple-migration), on a throwaway PostgreSQL (pg.sh: its own
# data directory in a temp dir, 127.0.0.1 only, never a real database).
#
# Two databases, the Haskell migrator on one, the Bend one on the other,
# each case run on both. A case is SAME when both exit the same, print the
# same on stdout, and leave the same database: the schema (pg_dump
# --schema-only), the rows of every table (pg_dump --data-only) and
# schema_migrations' names, checksums and times, in order. The times rows
# were made (the database's now()) are named by the order they are first
# seen in, so rows made in one transaction are seen to share one. stderr is
# shown on a DIFF, not compared: where the words differ (an SQL error:
# libpq's exception against psql's), they must. The last two cases are the
# Bend one's alone (OK or BAD): the password, and a row written by another
# between its read and its writes.
#
#   server/test/migrate.sh BEND_MIGRATE [HS_BUNDLE]   (BEND_MIGRATE:
#     `bend server/Migrate.bend -o BIN`; HS_BUNDLE: .#directo-backend-bundle-haskell)
#
# psql, pg_dump, initdb and pg_ctl from PATH. PGPORT (5497). KEEP=1 leaves
# the temp dir (and the database running) and says where.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
bend=$(realpath "$1")
hs=${2:-$(nix build --no-link --print-out-paths "$repo#directo-backend-bundle-haskell")}
PGPORT=${PGPORT:-5497}
T=$(mktemp -d "${TMPDIR:-/tmp}/directo-migrate.XXXXXX")
cleanup() {
  if [ -n "${KEEP:-}" ]; then echo "kept: $T (pg on $PGPORT)"; return; fi
  bash "$here/pg.sh" stop "$T/pg" > /dev/null 2>&1 || true
  rm -rf "$T"
}
trap cleanup EXIT

bash "$here/pg.sh" start "$T/pg" "$PGPORT" > /dev/null
A=postgres://directo@127.0.0.1:$PGPORT/directo
B=postgres://directo@127.0.0.1:$PGPORT/directo_b
q() { psql -h 127.0.0.1 -p "$PGPORT" -U postgres -qXtA -v ON_ERROR_STOP=1 "$@"; }
fresh() { # both databases made anew
  for d in directo directo_b; do
    q -d postgres -c "drop database if exists $d" -c "create database $d owner directo"
  done
}
fresh
mig="$repo/backend/migrations"

# each time (the database's now() when a row was made) named by its place
# among the times first seen, <t1>, <t2>, ...: two runs read the clock at
# different times, but rows of one transaction share one
times() {
  awk '{ out = ""; s = $0
         while (match(s, /[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?([+-][0-9]{2}(:[0-9]{2})?)?/)) {
           t = substr(s, RSTART, RLENGTH); if (!(t in n)) n[t] = ++k
           out = out substr(s, 1, RSTART - 1) "<t" n[t] ">"; s = substr(s, RSTART + RLENGTH) }
         print out s }'
}
# what a database is: its schema, its rows, its migrations' names and checksums
state() { # DB OUT
  pg_dump -h 127.0.0.1 -p "$PGPORT" -U postgres --schema-only --no-owner "$1" | grep -v '^\\\(un\)\?restrict ' > "$2.schema"
  pg_dump -h 127.0.0.1 -p "$PGPORT" -U postgres --data-only --no-owner --exclude-table=schema_migrations "$1" \
    | grep -v '^\\\(un\)\?restrict ' | times > "$2.data"
  if [ "$(q -d "$1" -c "select to_regclass('schema_migrations') is not null")" = t ]; then
    q -d "$1" -c "select filename || ' ' || checksum || ' ' || executed_at from schema_migrations order by filename" | times > "$2.rows"
  else
    echo "(no schema_migrations)" > "$2.rows"
  fi
}

same=0 fails=0
# run each migrator on its database with the scripts of DIR (env: ENV, more settings)
case_() { # NAME DIR [env assignments...]
  local name=$1 dir=$2; shift 2
  local c=$T/c.$same.$fails
  set +e
  env "$@" DATABASE_URL=$A MIGRATIONS_DIR="$dir" "$hs/bin/directo-migrate" > "$c.hs.out" 2> "$c.hs.err"; local rh=$?
  env "$@" DATABASE_URL=$B MIGRATIONS_DIR="$dir" "$bend" > "$c.bend.out" 2> "$c.bend.err"; local rb=$?
  set -e
  state directo "$c.hs"; state directo_b "$c.bend"
  local why=()
  [ "$rh" = "$rb" ] || why+=("exit $rh vs $rb")
  cmp -s "$c.hs.out" "$c.bend.out" || why+=(stdout)
  cmp -s "$c.hs.schema" "$c.bend.schema" || why+=(schema)
  cmp -s "$c.hs.data" "$c.bend.data" || why+=(rows)
  cmp -s "$c.hs.rows" "$c.bend.rows" || why+=(schema_migrations)
  if [ ${#why[@]} -eq 0 ]; then
    same=$((same + 1))
    echo "SAME  $name (exit $rh; $(wc -l < "$c.hs.rows") migrations; stdout $(wc -l < "$c.hs.out") lines)"
  else
    fails=$((fails + 1))
    echo "DIFF  $name: ${why[*]}"
    for f in out err rows; do echo "  -- $f"; diff "$c.hs.$f" "$c.bend.$f" | head -20 | sed 's/^/  /' || true; done
  fi
  if [ -n "${SHOW:-}" ]; then
    echo "  hs stdout:"; sed 's/^/    /' "$c.hs.out"; echo "  hs stderr:"; sed 's/^/    /' "$c.hs.err"
    echo "  bend stdout:"; sed 's/^/    /' "$c.bend.out"; echo "  bend stderr:"; sed 's/^/    /' "$c.bend.err"
  fi
}
# a copy of the migrations, changed by a command run in it
dir_() { # NAME CMD...
  local d=$T/d.$1; shift
  mkdir -p "$d"; cp "$mig"/*.sql "$d/"; (cd "$d" && "$@")
  echo "$d"
}

# 1. A new database, the real migrations; then again (all Ok)
case_ "fresh database" "$mig"
case_ "again: every script Ok" "$mig"

# 2. Each migrator's database read by the other: the same checksums
set +e
DATABASE_URL=$B MIGRATIONS_DIR=$mig "$hs/bin/directo-migrate" > "$T/x.hs" 2>&1; xh=$?
DATABASE_URL=$A MIGRATIONS_DIR=$mig "$bend" > "$T/x.bend" 2>&1; xb=$?
set -e
if [ $xh = 0 ] && [ $xb = 0 ] && ! grep -q -v -e '^Ok:' -e '^Initializing schema$' -e '^migrations: ok$' -e '^NOTICE:' "$T/x.hs" "$T/x.bend"; then
  same=$((same + 1)); echo "SAME  each reads the other's database: every script Ok (exit 0, 0)"
else
  fails=$((fails + 1)); echo "DIFF  each reads the other's database (exit $xh, $xb)"; cat "$T/x.hs" "$T/x.bend" | sed 's/^/  /'
fi

# 3. A new script after the others; a dotfile, skipped
d=$(dir_ new sh -c 'printf "create table probe_new (id serial primary key, note text not null default '\''é'\'');\ninsert into probe_new default values;\n" > V008__probe.sql; echo "select nosuch;" > .hidden.sql')
case_ "a new script (and a dotfile, skipped)" "$d"

# 4. A script changed after it ran: refused, the run stops there
d=$(dir_ changed sh -c 'echo "-- changed" >> V003__users.sql; printf "create table probe_late (id int);\n" > V009__late.sql')
case_ "a changed script (V003), a new one after it" "$d"

# 5. A script that fails: all of the run rolled back
d=$(dir_ failing sh -c 'printf "create table probe_a (id int);\n" > V010__a.sql; printf "create table probe_b (id int);\nselect no_such_column from probe_b;\n" > V011__bad.sql')
case_ "a failing script after a good one (all rolled back)" "$d"

# 6. On a new database: some scripts, then more with a changed one among them
fresh
d1=$(dir_ part1 sh -c 'rm V002__seed_products.sql V004__slugs_images.sql V005__contact_messages.sql V006__stripe.sql V007__prune.sql')
case_ "a new database, V001 and V003 only" "$d1"
d2=$(dir_ part2 sh -c 'rm V004__slugs_images.sql V005__contact_messages.sql V006__stripe.sql V007__prune.sql; echo "-- changed" >> V003__users.sql')
case_ "then V002 new, V003 changed: V002 kept, the run stops at V003" "$d2"

# 7. An empty directory; a missing one
fresh
mkdir -p "$T/d.empty"
case_ "an empty directory" "$T/d.empty"
case_ "a missing directory" "$T/d.none"

# 8. The settings missing
fresh
for v in DATABASE_URL MIGRATIONS_DIR; do
  if [ $v = DATABASE_URL ]; then
    (unset DATABASE_URL; MIGRATIONS_DIR=$mig "$hs/bin/directo-migrate" > "$T/e.hs" 2>&1; echo $? > "$T/e.hs.rc") || true
    (unset DATABASE_URL; MIGRATIONS_DIR=$mig "$bend" > "$T/e.bend" 2>&1; echo $? > "$T/e.bend.rc") || true
  else
    (unset MIGRATIONS_DIR; DATABASE_URL=$A "$hs/bin/directo-migrate" > "$T/e.hs" 2>&1; echo $? > "$T/e.hs.rc") || true
    (unset MIGRATIONS_DIR; DATABASE_URL=$B "$bend" > "$T/e.bend" 2>&1; echo $? > "$T/e.bend.rc") || true
  fi
  if cmp -s "$T/e.hs" "$T/e.bend" && cmp -s "$T/e.hs.rc" "$T/e.bend.rc"; then
    same=$((same + 1)); echo "SAME  $v unset: $(cat "$T/e.hs") (exit $(cat "$T/e.hs.rc"))"
  else
    fails=$((fails + 1)); echo "DIFF  $v unset"; diff "$T/e.hs" "$T/e.bend" | sed 's/^/  /' || true
  fi
done

# 9. A password in DATABASE_URL: it goes to PGPASSFILE (mode 0600), not to
# psql's command line (the database trusts 127.0.0.1, so any password does)
P=postgres://directo:s%3Acr%5Cet@127.0.0.1:$PGPORT/directo_b
pf=$T/pgpass
set +e
PGPASSFILE=$pf DATABASE_URL=$P MIGRATIONS_DIR=$mig "$bend" > "$T/p.out" 2>&1; pr=$?
set -e
if [ $pr = 0 ] && [ "$(stat -c %a "$pf")" = 600 ] && [ "$(cat "$pf")" = '*:*:*:directo:s\:cr\\et' ]; then
  same=$((same + 1)); echo "OK    (Bend only) a password in DATABASE_URL: to PGPASSFILE (0600: $(cat "$pf")), exit 0"
else
  fails=$((fails + 1)); echo "BAD   (Bend only) a password in DATABASE_URL (exit $pr, mode $(stat -c %a "$pf" 2>/dev/null))"; cat "$T/p.out" | sed 's/^/  /'
fi

# 10. The Bend one's own: a row written by another between its read and its
# writes (psql given as a program that writes it after the first run) stops
# the run, rolled back
cat > "$T/psql-race" <<EOF
#!$(command -v bash)
if [ ! -e "$T/race" ]; then
  touch "$T/race"; psql "\$@"; r=\$?
  psql -h 127.0.0.1 -p $PGPORT -U postgres -d directo_b -qXtA -c "insert into schema_migrations(filename, checksum) values ('V008__probe.sql', 'another')" > /dev/null
  exit \$r
fi
exec psql "\$@"
EOF
chmod +x "$T/psql-race"
set +e
DIRECTO_PSQL=$T/psql-race DATABASE_URL=$B MIGRATIONS_DIR=$T/d.new "$bend" > "$T/r.out" 2> "$T/r.err"; rr=$?
set -e
if [ $rr = 1 ] && grep -q 'schema_migrations changed after directo-migrate read it' "$T/r.err" \
   && [ "$(q -d directo_b -c "select to_regclass('probe_new') is null")" = t ]; then
  same=$((same + 1)); echo "OK    (Bend only) a row written between the read and the writes: refused, rolled back (exit 1)"
else
  fails=$((fails + 1)); echo "BAD   (Bend only) a row written between the read and the writes (exit $rr)"; cat "$T/r.out" "$T/r.err" | sed 's/^/  /'
fi

echo "$((same + fails)) cases: $same same (or ok), $fails not"
[ "$fails" = 0 ]
