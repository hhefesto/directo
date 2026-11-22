#!/usr/bin/env bash
# The Bend pages against the Reflex ones (compare.html, compare.js), in
# headless Chrome (drive.mjs; CHROME: the browser, google-chrome-stable), on
# one throwaway server: a PostgreSQL in a temp dir
# (server/test/pg.sh) with the real migrations, a backend on it, and nginx
# serving /reflex/ (the Reflex site), /bend/ (web/build.sh's), /static/ and
# /api/ (the backend), as the NixOS module's nginx does.
#
#   web/test/pages.sh BACKEND_BIN [REFLEX_SITE [HS_BUNDLE]]
#     BACKEND_BIN: the backend both pages talk to (the Bend one:
#     `bend server/Main.bend -o BIN`); REFLEX_SITE: .#website-reflex; HS_BUNDLE:
#     .#directo-backend-bundle-haskell (for directo-migrate)
#
# KEEP=1 leaves it all running and says where. PORT (3330), PGPORT (5494),
# BEND_PORT (3331).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
bin=$(realpath "$1")
reflex=${2:-$(nix build --no-link --print-out-paths "$repo#website-reflex")}
hs=${3:-$(nix build --no-link --print-out-paths "$repo#directo-backend-bundle-haskell")}
nginx=${NGINX_PKG:-$(nix build --no-link --print-out-paths nixpkgs#nginx)}
node=${NODE:-$(nix build --no-link --print-out-paths nixpkgs#nodejs)/bin/node}
port=${PORT:-3330} PGPORT=${PGPORT:-5494} BP=${BEND_PORT:-3331}
T=$(mktemp -d "${TMPDIR:-/tmp}/directo-pages.XXXXXX")
pids=()
cleanup() {
  if [ -n "${KEEP:-}" ]; then echo "kept: $T (http://127.0.0.1:$port/test/compare.html; pids ${pids[*]})"; return; fi
  [ -f "$T/nginx.pid" ] && kill "$(cat "$T/nginx.pid")" 2> /dev/null || true
  for p in "${pids[@]}"; do kill "$p" 2> /dev/null || true; done
  bash "$repo/server/test/pg.sh" stop "$T/pg" > /dev/null 2>&1 || true
  rm -rf "$T"
}
trap cleanup EXIT

url=$(bash "$repo/server/test/pg.sh" start "$T/pg" "$PGPORT")
DATABASE_URL=$url MIGRATIONS_DIR="$hs/share/directo/migrations" "$hs/bin/directo-migrate" > /dev/null
DATABASE_URL=$url DIRECTO_PORT=$BP "$bin" > "$T/backend.log" 2>&1 & pids+=($!)
bash "$repo/web/build.sh" "$T/bend" > "$T/build.log" 2>&1
mkdir -p "$T/tmp"
cat > "$T/nginx.conf" <<EOF
daemon on;
pid $T/nginx.pid;
error_log $T/nginx.err;
events {}
http {
  include $nginx/conf/mime.types;
  access_log off;
  client_body_temp_path $T/tmp; proxy_temp_path $T/tmp; fastcgi_temp_path $T/tmp; uwsgi_temp_path $T/tmp; scgi_temp_path $T/tmp;
  server {
    listen 127.0.0.1:$port;
    location /static/ { alias $repo/frontend/static/; }
    location /api/ { proxy_pass http://127.0.0.1:$BP; }
    location /reflex/ { alias $reflex/; }
    location /bend/ { alias $T/bend/; }
    location /test/ { alias $here/; }
  }
}
EOF
"$nginx/bin/nginx" -e "$T/nginx.err" -c "$T/nginx.conf" -p "$T"
for _ in $(seq 100); do curl -sf "127.0.0.1:$port/api/products" > /dev/null && break; sleep 0.1; done
timeout 1800 "$node" "$here/drive.mjs" "http://127.0.0.1:$port/test/compare.html" 1700 | tee "$T/report.txt"
grep -q " 0 differ$" "$T/report.txt"
