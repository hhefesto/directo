#!/usr/bin/env bash
# The pages, built: each bend-frp app bundled by bend (`bend PAGE.html -o`),
# then its stylesheets put in its head (they are served from /static, beside
# the pages, as the Reflex pages had them; the bundler would look for them as
# files) and the page named index.html. ~/src/bend-frp and the bend-*
# checkouts beside this repo.
#
#   web/build.sh OUT     (OUT/index.html, the storefront; OUT/admin/index.html)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$1 bend=${BEND:-bend}
mkdir -p "$out/admin"
links() { for c in "$@"; do printf '    <link rel="stylesheet" href="%s">\\n' "$c"; done; }
page() { # PAGE.html DIR CSS...
  local p=$1 d=$2; shift 2
  local t; t=$(mktemp -d)
  (cd "$here" && "$bend" "$p" -o "$t")
  sed "s|</head>|$(links "$@")</head>|" "$t/$p" > "$d/index.html"
  cp "$t"/*.js "$d/"
  rm -rf "$t"
}
page client.html "$out" /static/fonts/fonts.css /static/site/base.css /static/site/client.css
if [ -f "$here/admin.html" ]; then page admin.html "$out/admin" /static/fonts/fonts.css /static/site/base.css; fi
