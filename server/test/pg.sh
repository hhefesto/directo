#!/usr/bin/env bash
# A throwaway PostgreSQL for the tests: its own data directory under DIR,
# listening on 127.0.0.1:PORT only (and a socket in DIR), trust auth, no
# sudo. Never a real database: it is made here, and `stop` removes it.
#
#   server/test/pg.sh start DIR [PORT]   (prints the DATABASE_URL)
#   server/test/pg.sh stop DIR
#
# initdb, pg_ctl and psql from PATH (nix shell nixpkgs#postgresql for them).
set -euo pipefail
cmd=$1 dir=$2 port=${3:-5491}
case "$cmd" in
  start)
    mkdir -p "$dir"
    if [ ! -s "$dir/data/PG_VERSION" ]; then
      initdb -D "$dir/data" -U postgres --auth=trust -E UTF8 --locale=C > "$dir/initdb.log"
    fi
    pg_ctl -D "$dir/data" status > /dev/null 2>&1 || pg_ctl -D "$dir/data" -l "$dir/pg.log" -w -o "-c listen_addresses=127.0.0.1 -p $port -k $dir -c fsync=off" start > /dev/null
    psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -qtAX -c "select 1 from pg_roles where rolname='directo'" | grep -q 1 \
      || { psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -qX -c "create role directo login";
           psql -h 127.0.0.1 -p "$port" -U postgres -d postgres -qX -c "create database directo owner directo"; }
    echo "postgres://directo@127.0.0.1:$port/directo"
    ;;
  stop)
    [ -d "$dir/data" ] && pg_ctl -D "$dir/data" -w -m fast stop > /dev/null || true
    rm -rf "$dir"
    ;;
  *) echo "usage: pg.sh start|stop DIR [PORT]" >&2; exit 2 ;;
esac
