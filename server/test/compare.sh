#!/usr/bin/env bash
# The Bend backend against the Haskell one, on the same requests.
#
# A throwaway PostgreSQL in a temp dir (pg.sh: its own data directory,
# 127.0.0.1 only, never a real database) holds two databases, each migrated
# with the real migrations by the Haskell directo-migrate; the Haskell
# backend serves one, the Bend backend the other, with the same settings.
# Each request goes to both, in the same order, so the two databases go
# through the same states (the same ids, references and stock). A request
# is SAME when both answer the same status, media type, Location,
# Set-Cookie and body, after the values that cannot agree are masked: the
# times rows were made (both read the clock) and fresh UUIDs (sessions,
# sign-in states). The times' format is compared unmasked too: rows whose
# times are set to the same values in both databases. At the end each
# table is compared row by row, and every sequence's last value (an order
# the database refuses must take the same ids from them as Haskell's does).
#
#   server/test/compare.sh BIN [HS_BUNDLE]   (BIN: `bend Main.bend -o BIN`;
#                                             HS_BUNDLE: .#directo-backend-bundle-haskell,
#                                             built when not given)
#
# FILTER (only requests whose "METHOD PATH" contains it), SHOW=N (on a DIFF,
# print each body's first N bytes), KEEP=1 (leave the database and the
# backends running, and print where).
#
# No payment provider is enabled (both would call the real APIs); the
# webhooks' signatures are checked (their secrets are set), and Google's
# sign-in is enabled with a made-up client, so its login redirect and the
# callback's refusals are compared (a callback with a live state would ask
# Google: not sent).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
bin=$(realpath "$1")
hs=${2:-$(nix build --no-link --print-out-paths "$repo#directo-backend-bundle-haskell")}
only=${FILTER:-}
PGPORT=${PGPORT:-5493} HP=${HS_PORT:-3322} BP=${BEND_PORT:-3323}
T=$(mktemp -d "${TMPDIR:-/tmp}/directo-compare.XXXXXX")
pids=()
cleanup() {
  if [ -n "${KEEP:-}" ]; then echo "kept: $T (pg on $PGPORT, hs on $HP, bend on $BP; pids ${pids[*]})"; return; fi
  for p in "${pids[@]}"; do kill "$p" 2> /dev/null || true; done
  bash "$here/pg.sh" stop "$T/pg" > /dev/null 2>&1 || true
  rm -rf "$T"
}
trap cleanup EXIT

bash "$here/pg.sh" start "$T/pg" "$PGPORT" > /dev/null
A=postgres://directo@127.0.0.1:$PGPORT/directo
B=postgres://directo@127.0.0.1:$PGPORT/directo_b
psql -h 127.0.0.1 -p "$PGPORT" -U postgres -d postgres -qX -c "create database directo_b owner directo"
for u in "$A" "$B"; do
  DATABASE_URL=$u MIGRATIONS_DIR="$hs/share/directo/migrations" "$hs/bin/directo-migrate" > /dev/null
done
# SQL run on both databases
sql() { for d in directo directo_b; do psql -h 127.0.0.1 -p "$PGPORT" -U postgres -d "$d" -qXtA -v ON_ERROR_STOP=1 -c "$1" > /dev/null; done; }

export DIRECTO_PUBLIC_BASE_URL=https://tienda.example DIRECTO_COOKIE_SECURE=1
export STRIPE_WEBHOOK_SECRET=whsec_test MERCADOPAGO_WEBHOOK_SECRET=mp_secret
export DIRECTO_GOOGLE_CLIENT_ID=client-id.example DIRECTO_GOOGLE_CLIENT_SECRET=client-secret
unset MERCADOPAGO_ACCESS_TOKEN STRIPE_SECRET_KEY DIRECTO_ADMIN_PASSWORD_HASH DIRECTO_ADMIN_PASSWORD_HASH_FILE
DATABASE_URL=$A DIRECTO_PORT=$HP "$hs/bin/directo-backend" > "$T/hs.log" 2>&1 & pids+=($!)
DATABASE_URL=$B DIRECTO_PORT=$BP "$bin" > "$T/bend.log" 2>&1 & pids+=($!)
for p in $HP $BP; do
  for _ in $(seq 100); do curl -sf "127.0.0.1:$p/api/payment-config" > /dev/null && break; sleep 0.1; done
done

mask() { sed -E -e 's/[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z/<time>/g' \
  -e 's/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}/<uuid>/g'; }
same=0 fails=0
ha=$T/h.head hb=$T/h.body za=$T/z.head zb=$T/z.body
# the head's status, media type, Location, Set-Cookie (masked unless RAW)
head_of() { tr -d '\r' < "$1" | grep -i -E '^HTTP/|^content-type:|^location:|^set-cookie:' | sed -E 's/^HTTP\/[0-9.]+ ([0-9]+).*/\1/' \
  | { if [ -n "${RAW:-}" ]; then cat; else mask; fi; } | tr '\n' ' '; }
body_of() { if [ -n "${RAW:-}" ]; then cat "$1"; else mask < "$1"; fi; }
one() { # METHOD PATH COOKIE [BODY [TYPE]]; EXTRA: more headers, `|`-separated
  case "$1 $2" in *"$only"*) ;; *) return 0;; esac
  local args=(-s -X "$1") e
  [ -n "$3" ] && args+=(-H "Cookie: $3")
  [ $# -ge 4 ] && args+=(--data-binary "$4" -H "Content-Type: ${5:-application/json}")
  if [ -n "${EXTRA:-}" ]; then IFS='|' read -ra e <<< "$EXTRA"; for h in "${e[@]}"; do args+=(-H "$h"); done; fi
  curl "${args[@]}" -D "$ha" -o "$hb" "127.0.0.1:$HP$2" || true
  curl "${args[@]}" -D "$za" -o "$zb" "127.0.0.1:$BP$2" || true
  local a z
  a=$(head_of "$ha") z=$(head_of "$za")
  if [ "$a" = "$z" ] && cmp -s <(body_of "$hb") <(body_of "$zb"); then
    echo "SAME $1 $2 [${3:0:20}] $a"; same=$((same + 1))
  else
    echo "DIFF $1 $2 [${3:0:20}] hs: $a / bend: $z"; fails=$((fails + 1))
    if [ -n "${SHOW:-}" ]; then echo "  hs:   $(body_of "$hb" | head -c "$SHOW")"; echo "  bend: $(body_of "$zb" | head -c "$SHOW")"; fi
  fi
}

# Fixtures, the same in both databases: a customer and their session, an
# admin session, a product with little stock
U=11111111-1111-4111-8111-111111111111 AD=22222222-2222-4222-8222-222222222222
sql "INSERT INTO users (provider, provider_subject, email, name) VALUES ('google', 'sub-1', 'ana@example.com', 'Ana López')"
sql "INSERT INTO user_sessions (token, user_id) VALUES ('$U', 1)"
sql "INSERT INTO user_sessions (token, user_id, created_at) VALUES ('old-$U', 1, now() - interval '31 days')"
sql "INSERT INTO admin_sessions (token) VALUES ('$AD')"
sql "INSERT INTO admin_sessions (token, created_at) VALUES ('old-$AD', now() - interval '25 hours')"
sql "UPDATE products SET stock = 2 WHERE id = 3"
US="directo_user=$U" AS="directo_admin=$AD"

# The storefront
one GET /api/products ""
one GET /api/payment-config ""
one GET /api/auth/config ""
for p in /api/nope /api /api/products/ /api/products/x /api/orders /api/admin /api/admin/nope; do one GET "$p" ""; done
one POST /api/products ""
one DELETE /api/payment-config ""
one GET /api/orders/DIR-00000000-0000/status ""
addr='{"calle":"Av. Universidad","numero":"100","colonia":"Centro","codigoPostal":"76000","ciudad":"Querétaro","estado":"Querétaro","referencias":null}'
co() { printf '{"customerName":"%s","customerEmail":"%s","customerPhone":"442 123 4567","address":%s,"items":%s,"paymentProvider":%s}' "$1" "$2" "$addr" "$3" "${4:-null}"; }
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[]')"
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[{"ciProductId":999999,"ciQuantity":1}]')"
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[{"ciProductId":1,"ciQuantity":1},{"ciProductId":3,"ciQuantity":5}]')"
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[{"ciProductId":3,"ciQuantity":5},{"ciProductId":999999,"ciQuantity":1}]')"
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[{"ciProductId":1,"ciQuantity":2},{"ciProductId":3,"ciQuantity":1}]')"
one POST /api/orders "$US" "$(co "Ana López" "ana@example.com" '[{"ciProductId":5,"ciQuantity":1}]' '"stripe"')"
one POST /api/orders "a=1; $US; b=2" "$(co "Beto" "beto@example.com" '[{"ciProductId":3,"ciQuantity":1},{"ciProductId":7,"ciQuantity":3}]' '"mercadopago"')"
one POST /api/orders "" "$(co "Carla" "carla@example.com" '[{"ciProductId":3,"ciQuantity":1}]')"
one POST /api/orders "" '{"customerName":"x"}'
one POST /api/orders "" '{nope'
one POST /api/orders "" "$(co "Ana" "ana@example.com" '[]')" text/plain
ref=$(psql -h 127.0.0.1 -p "$PGPORT" -U postgres -d directo -qXtA -c "SELECT order_ref FROM orders ORDER BY id LIMIT 1")
one GET "/api/orders/$ref/status" ""
one GET /api/orders/x/status ""
one POST /api/contact "" '{"crName":"Ana","crEmail":"ana@example.com","crPhone":"","crMessage":"¿Tienen bombas de desagüe?"}'
one POST /api/contact "" '{"crName":"  ","crEmail":"a@b.c","crPhone":"1","crMessage":"hola"}'
one POST /api/contact "" '{"crName":"Ana","crEmail":"","crPhone":"1","crMessage":"hola"}'
one POST /api/contact "" '{"crName":"Ana","crEmail":"a@b.c","crPhone":"1","crMessage":"\n\t "}'
one POST /api/contact "" '{"crName":"Ana","crEmail":"a@b.c","crPhone":"1"}'
one POST /api/contact "" '{"crName":"Beto","crEmail":"b@b.c","crPhone":"2","crMessage":"m","extra":1}'
one POST /api/contact "" '[]'
one POST /api/contact "" 'x' text/plain
# The customer's session
for c in "" "$US" "a=1;$US" "directo_user=nope" "directo_user=old-$U" "directo_user" "$AS"; do
  one GET /api/me "$c"
  one GET /api/my-orders "$c"
done
# Google's sign-in (a made-up client): the login redirect (its state
# masked), an unknown provider, and callbacks refused before Google is asked
one GET /api/auth/google/login ""
one GET /api/auth/facebook/login ""
one GET /api/auth/google/callback ""
one GET "/api/auth/google/callback?code=abc" ""
one GET "/api/auth/google/callback?code=abc&state=not-a-state" ""
one GET "/api/auth/facebook/callback?code=abc&state=x" ""
one POST /api/logout ""
one POST /api/logout "directo_user=nope"
# Webhooks: Stripe signs "<t>.<body>", Mercado Pago "id:..;request-id:..;ts:..;"
sig() { printf '%s' "$2" | openssl dgst -sha256 -hmac "$1" | sed 's/^.*= //'; }
sql "UPDATE orders SET stripe_session_id = 'cs_test_1', payment_provider = 'stripe' WHERE id = 2"
sql "UPDATE orders SET stripe_session_id = 'cs_test_2', payment_provider = 'stripe' WHERE id = 3"
ev() { printf '{"id":"evt_1","type":"%s","data":{"object":{"id":"%s","payment_status":"%s"}}}' "$1" "$2" "$3"; }
st() { local b=$1 t=1700000000; EXTRA="Stripe-Signature: t=$t,v1=$(sig "$STRIPE_WEBHOOK_SECRET" "$t.$b")" one POST /api/webhooks/stripe "" "$b" application/octet-stream; }
b1=$(ev checkout.session.completed cs_test_1 unpaid)
one POST /api/webhooks/stripe "" "$b1" application/octet-stream
EXTRA="Stripe-Signature: t=1,v1=00" one POST /api/webhooks/stripe "" "$b1" application/octet-stream
EXTRA="Stripe-Signature: t=1700000000,v1=$(sig "$STRIPE_WEBHOOK_SECRET" "1700000000.$b1")" one POST /api/webhooks/stripe "" "$b1" application/json
st "$b1"
st "$(ev checkout.session.completed cs_test_1 paid)"
st "$(ev checkout.session.completed cs_test_1 paid)"
st "$(ev checkout.session.expired cs_test_2 unpaid)"
st "$(ev checkout.session.completed cs_unknown paid)"
st '{"type":"checkout.session.completed"}'
st 'not json'
EXTRA="Stripe-Signature: t=9,v1=00,v1=$(sig "$STRIPE_WEBHOOK_SECRET" "9.$(ev x cs_test_1 paid)")" one POST /api/webhooks/stripe "" "$(ev x cs_test_1 paid)"
one GET "/api/orders/$ref/status" ""
mp() { local d=$1 r=$2 t=1700000001; EXTRA="x-signature: ts=$t,v1=$(sig "$MERCADOPAGO_WEBHOOK_SECRET" "id:$d;request-id:$r;ts:$t;")|x-request-id: $r" one POST /api/webhooks/mercadopago "" "$3"; }
one POST /api/webhooks/mercadopago "" '{"type":"payment","data":{"id":"123"}}'
EXTRA="x-signature: ts=1,v1=00" one POST /api/webhooks/mercadopago "" '{"type":"payment","data":{"id":"123"}}'
mp 123 req-1 '{"type":"payment","data":{"id":"123"}}'
mp 124 req-2 '{"topic":"payment","data":{"id":124}}'
mp 125 req-3 '{"type":"merchant_order","data":{"id":"125"}}'
one POST /api/webhooks/mercadopago "" 'x' text/plain
one POST /api/webhooks/mercadopago "" '{nope'
# The admin
one POST /api/admin/login "" '{"lrPassword":"wrong"}'
one POST /api/admin/login "" '{"lrPassword":"directo"}'
one POST /api/admin/login "" '{"lrPassword":1}'
one POST /api/admin/login "" '{}'
one GET /api/admin/login ""
for c in "" "$AS" "x=1; $AS" "directo_admin=nope" "directo_admin=old-$AD" "$US"; do
  one GET /api/admin/me "$c"
  one GET /api/admin/orders "$c"
done
pi() { printf '{"piSku":"%s","piSlug":"%s","piName":"%s","piCategory":"%s","piBrand":"Mabe","piPriceCents":%s,"piStock":4,"piWeightGrams":%s,"piImageUrl":%s,"piActive":%s}' "$@"; }
one GET /api/admin/products "$AS"
one POST /api/admin/products "$AS" "$(pi NEW-1 nuevo-1 "Tapa nueva" Cocina 12345 null null true)"
one POST /api/admin/products "$AS" "$(pi NEW-2 nuevo-2 "Banda" AiresAcondicionados 99 250 '"/static/x.jpg"' false)"
one POST /api/admin/products "$AS" "$(pi NEW-3 nuevo-3 "X" "Aires Acondicionados" 1 null null true)"
one POST /api/admin/products "" "$(pi NEW-3 nuevo-3 "X" Nope 1 null null true)"
one POST /api/admin/products "" "$(pi NEW-4 nuevo-4 "X" Otros 1 null null true)"
one PUT /api/admin/products/1 "$AS" "$(pi DIR-0001 kit "Kit esprea y regulador" Cocina 31000 300 null true)"
one PUT /api/admin/products/999999 "$AS" "$(pi Z z Z Otros 1 null null true)"
one PUT /api/admin/products/abc "$AS" "$(pi Z z Z Otros 1 null null true)"
one PUT /api/admin/products/99999999999999999999 "$AS" "$(pi Z z Z Nope 1 null null true)"
one DELETE /api/admin/products/2 "$AS"
one DELETE /api/admin/products/999999 "$AS"
one GET /api/products ""
one GET /api/admin/products "$AS"
for q in "" "?status=created" "?status=paid" "?status=cancelled" "?status=Paid" "?status=bogus" "?status=" "?other=1"; do one GET "/api/admin/orders$q" "$AS"; done
for i in 1 2 3 4 5 999999 -1 abc 99999999999999999999 9223372036854775807 9223372036854775808 -9223372036854775808 -9223372036854775809; do
  one GET "/api/admin/orders/$i" "$AS"
  one GET "/api/admin/orders/$i/guia" "$AS"
done
one GET /api/admin/orders/1 ""
one POST /api/admin/orders/1/mark-paid "$AS"
one POST /api/admin/orders/1/mark-paid "$AS"
one POST /api/admin/orders/1/ship "$AS" '{"srWaybill":"1234567890"}'
one POST /api/admin/orders/1/ship "$AS" '{"srWaybill":"1234567890"}'
one POST /api/admin/orders/1/complete "$AS"
one POST /api/admin/orders/1/cancel "$AS"
one POST /api/admin/orders/4/cancel "$AS"
one POST /api/admin/orders/5/ship "$AS" '{"srWaybill":"x"}'
one POST /api/admin/orders/5/mark-paid "$AS"
one POST /api/admin/orders/999999/mark-paid "$AS"
one POST /api/admin/orders/abc/mark-paid "$AS"
one POST /api/admin/orders/1/ship "$AS" '{}'
one POST /api/admin/orders/1/mark-paid ""
one GET /api/admin/orders/1 "$AS"
one GET /api/admin/orders/5 "$AS"
one GET /api/products ""
one GET /api/admin/customers "$AS"
for e in ana@example.com beto@example.com nobody@example.com "a%20b"; do one GET "/api/admin/customers/$e/orders" "$AS"; done
one GET /api/admin/messages "$AS"
one POST /api/admin/messages/1/read "$AS"
one POST /api/admin/messages/1/read "$AS"
one POST /api/admin/messages/999/read "$AS"
one POST /api/admin/messages/abc/read "$AS"
one GET /api/admin/messages "$AS"
one GET /api/my-orders "$US"
# The times' format, unmasked: rows set to the same times in both
sql "UPDATE orders SET created_at = '2026-07-09 18:04:05.1234+00' WHERE id = 1"
sql "UPDATE orders SET created_at = '2026-07-09 18:04:05+00' WHERE id = 2"
sql "UPDATE orders SET created_at = '2026-07-10 00:00:00.000001+00' WHERE id = 3"
sql "UPDATE orders SET created_at = '2026-01-02 03:04:05.5+00' WHERE id > 3"
sql "UPDATE contact_messages SET created_at = '2026-07-09 18:04:05.100+00', read_at = CASE WHEN read_at IS NULL THEN NULL ELSE '2026-07-09 19:00:00.999999+00'::timestamptz END"
RAW=1 one GET /api/admin/orders "$AS"
RAW=1 one GET /api/admin/orders/1 "$AS"
RAW=1 one GET /api/admin/customers "$AS"
RAW=1 one GET /api/admin/messages "$AS"
RAW=1 one GET /api/my-orders "$US"
# Bodies that do not read, and the edges of what does: each refused in
# aeson's words (its tokenizer's, or a field's), or read as aeson reads it
ct() { printf '{"crName":%s,"crEmail":"a@b.c","crPhone":"1","crMessage":"m"}' "$1"; }
for b in '' '   ' '{' '{"crName"' '{"crName":' '{"crName":"Ana"' '{"crName":"Ana",' '{"crName":"Ana",}' '{"crName":"Ana" "x"}' \
    '{"crName" 1}' '{,}' '[1,]' '[1 2]' '[' 'nul' 'nulx' 'tru' 'true x' '{} x' '01' '-' '-x' '1.' '1.x' '1e' '1ex' '1e+' '1e+x' \
    '1E5' '-0' '0.5e-3' '"abc' '"a\x"' '"\u12"' '"\ud800"' '"\udc00"' '"😀"' '"\ud83dx"' '"é"' \
    'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx' "$(printf '\xc3\xa9t\xc3\xa91')" "$(printf '\x01\x0eH\x7f\x1b')" \
    "$(printf '"a\tb"')" "$(printf '"\xff"')" "$(printf '"\xc0\x80"')" "$(printf '"\xc3\xa9"')" "$(printf '"\xed\xa0\x80"')" \
    "$(printf '"\xf4\x90\x80\x80"')" "$(printf '"\xe2\x82"')" '{"crName":1,"crEmail":2}' "$(ct null)" "$(ct '"a","crName":2')" \
    "$(ct '"é \\" \\\\ \/ \b\f\n\r\t"')" "$(ct "$(printf '"\xc3\xa9\xe2\x82\xac\xf0\x9f\x98\x80"')")" '[1,2,3]' '"x"' 'null' '7' ; do
  one POST /api/contact "" "$b"
done
cq() { printf '{"customerName":"Q","customerEmail":"q@example.com","customerPhone":"1","address":%s,"items":[{"ciProductId":%s,"ciQuantity":%s}]%s}' "${4:-$addr}" "$1" "$2" "${3:-}"; }
for q in 1e30 1.5 -1 0 0.0 2.0 1e2 '"1"' 99999999999999999999 1e-2 10e-1 123456789e-3 1.23e7 0.000001 12345678.9 1234567.8 \
    9223372036854775807 9223372036854775808 -9223372036854775808 -9223372036854775809 1e19 -1e18 true null '[]'; do
  one POST /api/orders "" "$(cq 1 "$q")"
done
for p in 1.5 9223372036854775807 9223372036854775808 -9223372036854775808 0 '"1"' 1e3; do
  one POST /api/orders "" "$(cq "$p" 1)"
done
one POST /api/orders "" "$(cq 1 1 ',"paymentProvider":5')"
one POST /api/orders "" "$(cq 1 1 ',"paymentProvider":"nope"')"
one POST /api/orders "" "$(cq 1 1 '' '{"calle":1}')"
one POST /api/orders "" "$(cq 1 1 '' '{"calle":"c"}')"
one POST /api/orders "" "$(cq 1 1 '' '[]')"
one POST /api/orders "" '{"customerName":"Q","customerEmail":"q@example.com","customerPhone":"1","address":'"$addr"',"items":{}}'
one POST /api/orders "" '{"customerName":"Q","customerEmail":"q@example.com","customerPhone":"1","address":'"$addr"',"items":[1]}'
one POST /api/orders "" '{"customerName":"Q","customerEmail":"q@example.com","customerPhone":"1","address":'"$addr"',"items":[{"ciProductId":1}]}'
one POST /api/orders "" '{"customerName":"Q","customerEmail":"q@example.com","customerPhone":"1","address":'"$addr"',"items":[{"ciProductId":1,"ciQuantity":1},{"ciProductId":1,"ciQuantity":1}]}'
one POST /api/orders "" '{"customerEmail":"q@example.com","items":7}'
pj() { printf '{"piSku":"%s","piSlug":"%s","piName":"N","piCategory":%s,"piBrand":"B","piPriceCents":%s,"piStock":%s,"piWeightGrams":%s,"piImageUrl":null,"piActive":%s}' "$1" "$1" "$2" "$3" "$4" "$5" "$6"; }
one POST /api/admin/products "$AS" "$(pj E-1 '"Otros"' 1 1 null '"yes"')"
one POST /api/admin/products "$AS" "$(pj E-2 5 1 1 null true)"
one POST /api/admin/products "$AS" "$(pj E-3 "$(printf '"Se\xc3\xb1al"')" 1 1 null true)"
one POST /api/admin/products "$AS" "$(pj E-4 '"Otros"' -5 1 null true)"
one POST /api/admin/products "$AS" "$(pj E-5 '"Otros"' 1 3000000000 null true)"
one POST /api/admin/products "$AS" "$(pj E-6 '"Otros"' 1 1 '"x"' true)"
one POST /api/admin/products "$AS" "$(pj E-7 '"Otros"' 1e2 2.0 1e1 false)"
one POST /api/admin/products "$AS" "$(pj E-8 '"Aires Acondicionados"' 1 1 null true)"
one PUT /api/admin/products/1 "$AS" "$(pj DIR-0001 '"Cocina"' 1.5 1 null true)"
one POST /api/admin/login "" '{"lrPassword":null}'
one POST /api/admin/login "" '"x"'
one POST /api/admin/login "" '{"lrPassword":"directo"} x'
one POST /api/admin/orders/1/ship "$AS" '{"srWaybill":5}'
one POST /api/admin/orders/1/ship "$AS" '{nope'
one POST /api/webhooks/mercadopago "" '[1,2'
one POST /api/webhooks/mercadopago "" '{} x'
one POST /api/webhooks/mercadopago "" ''
# Ids that do not read, whatever else the request says
for m in GET POST PUT DELETE; do
  one $m /api/admin/orders/abc "$AS"
  one $m /api/admin/products/abc ""
  one $m /api/admin/messages/x/read "$AS"
done
one PUT /api/admin/products/abc "$AS" '{nope'
one PUT /api/admin/products/abc "$AS" 'x' text/plain
one GET /api/admin/orders/1/ "$AS"
one GET /api/admin/orders/%2B5 "$AS"
one GET /api/admin/orders/%205 "$AS"
one GET /api/admin/orders//guia "$AS"
one POST /api/admin/messages/99999999999999999999/read "$AS"
one GET /api/admin/orders/-0/guia "$AS"
one GET /api/admin/orders/00000000000000000000001 "$AS"
one GET /api/admin/orders/abc/nope "$AS"
# Signing out
one POST /api/logout "$US"
one GET /api/me "$US"
one POST /api/admin/logout "$AS"
one GET /api/admin/me "$AS"
one POST /api/admin/logout ""

echo "$((same + fails)) requests: $same same, $fails differ"
# the databases after it all, row by row
for t in products orders order_items order_events contact_messages users user_sessions admin_sessions sequences; do
  q="SELECT * FROM $t ORDER BY 1"
  case $t in
    orders) q="SELECT id, order_ref, status, customer_name, customer_email, total_cents, dhl_waybill, user_id, payment_provider, stripe_session_id, mp_payment_id, mp_status FROM orders ORDER BY id";;
    order_events) q="SELECT id, order_id, from_status, to_status, note FROM order_events ORDER BY id";;
    products) q="SELECT id, sku, slug, name, category, price_cents, stock, weight_grams, image_url, active FROM products ORDER BY id";;
    contact_messages) q="SELECT id, name, email, phone, message, read_at IS NULL FROM contact_messages ORDER BY id";;
    users) q="SELECT id, provider, provider_subject, email, name FROM users ORDER BY id";;
    user_sessions|admin_sessions) q="SELECT count(*) FROM $t";;
    sequences) q="SELECT sequencename, last_value FROM pg_sequences ORDER BY 1";;
  esac
  if cmp -s <(psql -h 127.0.0.1 -p "$PGPORT" -U postgres -d directo -qXtA -c "$q") <(psql -h 127.0.0.1 -p "$PGPORT" -U postgres -d directo_b -qXtA -c "$q"); then
    echo "table $t: SAME"
  else echo "table $t: DIFF"; fails=$((fails + 1)); fi
done
[ "$fails" -eq 0 ]
