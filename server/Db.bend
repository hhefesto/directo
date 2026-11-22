import Base
import ./Pg.bend as P
import ../shared/Types.bend as T
import ../shared/Int.bend as I
import ../../bend-json/Json.bend as J

# Db: all the SQL (backend/src/Db.hs), each function the same query on the
# same tables, run through Pg.bend. A query prints its rows as one JSON
# array of arrays, read here column by column into Types.bend's records.
#
# Where Db.hs keeps a transaction open across several queries with Haskell
# between them (createOrder, transition), the Bend decides first, on what
# it read, and then one script does the writing in one transaction, guarded
# so that it does nothing when what was read has changed since:
#
# - createOrder reads the cart's products, checks the cart (`db.cart.check`,
#   pure: the first item missing or short of stock, in the cart's order,
#   says why not), then inserts the order, its items and its first event in
#   one transaction (Db.hs's reads take no locks either);
# - transition reads the order's state, checks the move against the legal
#   ones (`db.legal`, pure), then moves it only if it is still in that state
#   (compare and swap), with its event and, entering Paid, the stock taken;
#   if the state changed meanwhile it reads it again (Db.hs locks the row
#   instead: the same outcome, as if one went first).
#
# Every def is prefixed `db.` (a program's defs share one namespace).

# Reading results
# ---------------

def db.rows.of(~X: Data, ~f: List<&2, J.js.Json> -> X, rs: List<&2, J.js.Json>) -> List<&2, X>:
  match rs:
    case Nil{}:
      []
    case Con{r, rest}:
      f(P.pg.cols(r)) <> db.rows.of(~X, ~f, rest)

def db.res.rows(~X: Data, ~f: List<&2, J.js.Json> -> X, r: Result<&2, &2, String, J.js.Json>) -> Result<&2, &2, String, List<&2, X>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{j}:
      Done{db.rows.of(~X, ~f, P.pg.rows(j))}

# the rows a query printed, each read by f
def db.list(~X: Data, ~f: List<&2, J.js.Json> -> X, +cfg: P.pg.Cfg, q: P.pg.Q) -> IO(Result<&2, &2, String, List<&2, X>>):
  IO.bind(Result<&2, &2, String, J.js.Json>, Result<&2, &2, String, List<&2, X>>, P.pg.one(cfg, q),
    r => IO.pure(Result<&2, &2, String, List<&2, X>>, db.res.rows(~X, ~f, r)))

def db.head(-X: Data, r: Result<&2, &2, String, List<&2, X>>) -> Result<&2, &2, String, Maybe<&2, X>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{xs}:
      Done{List.head(&2, X, xs)}

# its first row (listToMaybe)
def db.first(~X: Data, ~f: List<&2, J.js.Json> -> X, +cfg: P.pg.Cfg, q: P.pg.Q) -> IO(Result<&2, &2, String, Maybe<&2, X>>):
  IO.bind(Result<&2, &2, String, List<&2, X>>, Result<&2, &2, String, Maybe<&2, X>>, db.list(~X, ~f, cfg, q),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, X>>, db.head(X, r)))

def db.unit.of(r: Result<&2, &2, String, J.js.Json>) -> Result<&2, &2, String, Unit>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{j}:
      Done{Unit{}}

# a query run for what it does
def db.exec(+cfg: P.pg.Cfg, q: P.pg.Q) -> IO(Result<&2, &2, String, Unit>):
  IO.bind(Result<&2, &2, String, J.js.Json>, Result<&2, &2, String, Unit>, P.pg.one(cfg, q),
    r => IO.pure(Result<&2, &2, String, Unit>, db.unit.of(r)))

def db.count.of(r: Result<&2, &2, String, J.js.Json>) -> Result<&2, &2, String, Nat>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{j}:
      Done{P.pg.nat(j)}

# a query that prints a number
def db.count(+cfg: P.pg.Cfg, +one: Bool, qs: List<&2, P.pg.Q>) -> IO(Result<&2, &2, String, Nat>):
  IO.bind(Result<&2, &2, String, J.js.Json>, Result<&2, &2, String, Nat>, P.pg.run(cfg, one, qs),
    r => IO.pure(Result<&2, &2, String, Nat>, db.count.of(r)))

def db.positive(r: Result<&2, &2, String, Nat>) -> Result<&2, &2, String, Bool>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{n}:
      Done{Nat.is_gt(n, 0n)}

def db.any(+cfg: P.pg.Cfg, +one: Bool, qs: List<&2, P.pg.Q>) -> IO(Result<&2, &2, String, Bool>):
  IO.bind(Result<&2, &2, String, Nat>, Result<&2, &2, String, Bool>, db.count(cfg, one, qs),
    r => IO.pure(Result<&2, &2, String, Bool>, db.positive(r)))

# SQL pieces
# ----------

# a timestamptz as aeson's UTCTime text wants it (Pg.bend's pg.time)
def db.ts(+col: String) -> String:
  "to_char(" ++ col ++ " AT TIME ZONE 'UTC', 'YYYY-MM-DD\"T\"HH24:MI:SS.US')"

# rows as a JSON array of arrays, in an order
def db.agg(+cols: String, +order: String) -> String:
  "coalesce(jsonb_agg(jsonb_build_array(" ++ cols ++ ") ORDER BY " ++ order ++ "), '[]')"

def db.agg1(+cols: String) -> String:
  "coalesce(jsonb_agg(jsonb_build_array(" ++ cols ++ ")), '[]')"

def db.t(+s: String) -> Maybe<&2, String>:
  Some{s}

def db.n(+n: Nat) -> Maybe<&2, String>:
  Some{Nat.show(n)}

# Products
# --------

def db.product.cols() -> String:
  "id, sku, slug, name, category, brand, price_cents, stock, weight_grams, image_url, active"

def db.product.r(+r: List<&2, J.js.Json>) -> T.ty.Product:
  T.ty.Product{P.pg.nat(P.pg.col(r, 0n)), P.pg.text(P.pg.col(r, 1n)), P.pg.text(P.pg.col(r, 2n)), P.pg.text(P.pg.col(r, 3n)),
    T.ty.cat.of.db(P.pg.text(P.pg.col(r, 4n))), P.pg.text(P.pg.col(r, 5n)), P.pg.nat(P.pg.col(r, 6n)), P.pg.nat(P.pg.col(r, 7n)),
    P.pg.mnat(P.pg.col(r, 8n)), P.pg.mtext(P.pg.col(r, 9n)), P.pg.bool(P.pg.col(r, 10n))}

def db.product(r: List<&2, J.js.Json>) -> T.ty.Product:
  db.product.r(r)

def db.products(+cfg: P.pg.Cfg) -> IO(Result<&2, &2, String, List<&2, T.ty.Product>>):
  db.list(~T.ty.Product, ~db.product, cfg, P.pg.Q{"SELECT " ++ db.agg(db.product.cols(), "name") ++ " FROM products WHERE active", []})

def db.products.all(+cfg: P.pg.Cfg) -> IO(Result<&2, &2, String, List<&2, T.ty.Product>>):
  db.list(~T.ty.Product, ~db.product, cfg, P.pg.Q{"SELECT " ++ db.agg(db.product.cols(), "name") ++ " FROM products", []})

def db.mint(m: Maybe<&2, I.in.I>) -> Maybe<&2, String>:
  match m:
    case None{}:
      None{}
    case Some{i}:
      Some{I.in.show(i)}

def db.input.args(p: T.ty.PInput) -> List<&2, Maybe<&2, String>>:
  match p:
    case T.ty.PInput{sku, slug, name, cat, brand, price, stock, weight, image, active}:
      [Some{sku}, Some{slug}, Some{name}, Some{T.ty.cat.name(cat)}, Some{brand}, Some{I.in.show(price)}, Some{I.in.show(stock)},
       db.mint(weight), image, Some{P.pg.btext(active)}]

def db.returning(+stmt: String) -> String:
  "WITH r AS (" ++ stmt ++ " RETURNING " ++ db.product.cols() ++ ") SELECT " ++ db.agg1(db.product.cols()) ++ " FROM r"

def db.product.made(r: Result<&2, &2, String, Maybe<&2, T.ty.Product>>) -> Result<&2, &2, String, T.ty.Product>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{None{}}:
      Fail{"no product made"}
    case Done{Some{p}}:
      Done{p}

def db.product.insert(+cfg: P.pg.Cfg, p: T.ty.PInput) -> IO(Result<&2, &2, String, T.ty.Product>):
  IO.bind(Result<&2, &2, String, Maybe<&2, T.ty.Product>>, Result<&2, &2, String, T.ty.Product>,
    db.first(~T.ty.Product, ~db.product, cfg, P.pg.Q{db.returning("INSERT INTO products (sku, slug, name, category, brand, price_cents, stock, weight_grams, image_url, active) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)"),
      db.input.args(p)}),
    r => IO.pure(Result<&2, &2, String, T.ty.Product>, db.product.made(r)))

def db.product.update(+cfg: P.pg.Cfg, +pid: String, p: T.ty.PInput) -> IO(Result<&2, &2, String, Maybe<&2, T.ty.Product>>):
  db.first(~T.ty.Product, ~db.product, cfg, P.pg.Q{db.returning("UPDATE products SET sku=$1, slug=$2, name=$3, category=$4, brand=$5, price_cents=$6, stock=$7, weight_grams=$8, image_url=$9, active=$10, updated_at=NOW() WHERE id=$11"),
    List.append(&2, Maybe<&2, String>, db.input.args(p), [Some{pid}])})

def db.product.off(+cfg: P.pg.Cfg, +pid: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE products SET active = FALSE, updated_at = NOW() WHERE id = $1", [Some{pid}]})

# Orders
# ------

def db.summary.cols() -> String:
  "id, order_ref, status, customer_name, total_cents, dhl_waybill, " ++ db.ts("created_at")

def db.summary.at(+r: List<&2, J.js.Json>, +k: Nat) -> T.ty.Summary:
  T.ty.Summary{P.pg.nat(P.pg.col(r, k)), P.pg.text(P.pg.col(r, Nat.add(k, 1n))), T.ty.st.of.db(P.pg.text(P.pg.col(r, Nat.add(k, 2n)))),
    P.pg.text(P.pg.col(r, Nat.add(k, 3n))), P.pg.nat(P.pg.col(r, Nat.add(k, 4n))), P.pg.mtext(P.pg.col(r, Nat.add(k, 5n))),
    P.pg.time(P.pg.text(P.pg.col(r, Nat.add(k, 6n))))}

def db.summary(r: List<&2, J.js.Json>) -> T.ty.Summary:
  db.summary.at(r, 0n)

def db.orders.where(+cfg: P.pg.Cfg, +cond: String, args: List<&2, Maybe<&2, String>>) -> IO(Result<&2, &2, String, List<&2, T.ty.Summary>>):
  db.list(~T.ty.Summary, ~db.summary, cfg, P.pg.Q{"SELECT " ++ db.agg(db.summary.cols(), "created_at DESC") ++ " FROM orders WHERE " ++ cond, args})

def db.st.opt(m: Maybe<&2, T.ty.St>) -> Maybe<&2, String>:
  match m:
    case None{}:
      None{}
    case Some{s}:
      Some{T.ty.st.db(s)}

# all orders, or those in one state, newest first
def db.orders(+cfg: P.pg.Cfg, +m: Maybe<&2, T.ty.St>) -> IO(Result<&2, &2, String, List<&2, T.ty.Summary>>):
  db.orders.where(cfg, "$1 IS NULL OR status = $2", [db.st.opt(m), db.st.opt(m)])

def db.orders.user(+cfg: P.pg.Cfg, +uid: Nat) -> IO(Result<&2, &2, String, List<&2, T.ty.Summary>>):
  db.orders.where(cfg, "user_id = $1", [db.n(uid)])

def db.orders.email(+cfg: P.pg.Cfg, +email: String) -> IO(Result<&2, &2, String, List<&2, T.ty.Summary>>):
  db.orders.where(cfg, "customer_email = $1", [Some{email}])

# id, state as stored, payment provider and Stripe session of the order
# with this reference
type db.ByRef is Data:
  db.ByRef{id: Nat, st: T.ty.St, provider: Maybe<&2, String>, session: Maybe<&2, String>}

def db.byref.r(+r: List<&2, J.js.Json>) -> db.ByRef:
  db.ByRef{P.pg.nat(P.pg.col(r, 0n)), T.ty.st.of.db(P.pg.text(P.pg.col(r, 1n))), P.pg.mtext(P.pg.col(r, 2n)), P.pg.mtext(P.pg.col(r, 3n))}

def db.byref(r: List<&2, J.js.Json>) -> db.ByRef:
  db.byref.r(r)

def db.order.ref(+cfg: P.pg.Cfg, +ref: String) -> IO(Result<&2, &2, String, Maybe<&2, db.ByRef>>):
  db.first(~db.ByRef, ~db.byref, cfg, P.pg.Q{"SELECT " ++ db.agg1("id, status, payment_provider, stripe_session_id") ++ " FROM orders WHERE order_ref = $1", [Some{ref}]})

def db.nat.row(r: List<&2, J.js.Json>) -> Nat:
  P.pg.nat(P.pg.col(r, 0n))

# the order a Stripe Checkout Session was made for
def db.order.stripe(+cfg: P.pg.Cfg, +sid: String) -> IO(Result<&2, &2, String, Maybe<&2, Nat>>):
  db.first(~Nat, ~db.nat.row, cfg, P.pg.Q{"SELECT " ++ db.agg1("id") ++ " FROM orders WHERE stripe_session_id = $1", [Some{sid}]})

def db.addr.at(+r: List<&2, J.js.Json>, +k: Nat) -> T.ty.Addr:
  T.ty.Addr{P.pg.text(P.pg.col(r, k)), P.pg.text(P.pg.col(r, Nat.add(k, 1n))), P.pg.text(P.pg.col(r, Nat.add(k, 2n))),
    P.pg.text(P.pg.col(r, Nat.add(k, 3n))), P.pg.text(P.pg.col(r, Nat.add(k, 4n))), P.pg.text(P.pg.col(r, Nat.add(k, 5n))),
    P.pg.mtext(P.pg.col(r, Nat.add(k, 6n)))}

def db.line.r(+r: List<&2, J.js.Json>) -> T.ty.Line:
  T.ty.Line{P.pg.text(P.pg.col(r, 0n)), P.pg.text(P.pg.col(r, 1n)), P.pg.nat(P.pg.col(r, 2n)), P.pg.nat(P.pg.col(r, 3n)), P.pg.mnat(P.pg.col(r, 4n))}

def db.line(r: List<&2, J.js.Json>) -> T.ty.Line:
  db.line.r(r)

def db.lines.of(rs: List<&2, J.js.Json>) -> List<&2, T.ty.Line>:
  match rs:
    case Nil{}:
      []
    case Con{r, rest}:
      db.line(P.pg.cols(r)) <> db.lines.of(rest)

def db.detail.row(+r: List<&2, J.js.Json>, ls: J.js.Json) -> T.ty.Detail:
  T.ty.Detail{db.summary.at(r, 0n), P.pg.text(P.pg.col(r, 7n)), P.pg.text(P.pg.col(r, 8n)), db.addr.at(r, 9n),
    db.lines.of(P.pg.rows(ls)), P.pg.mtext(P.pg.col(r, 16n)), P.pg.mtext(P.pg.col(r, 17n))}

def db.detail.of(rows: List<&2, J.js.Json>, ls: J.js.Json) -> Maybe<&2, T.ty.Detail>:
  match rows:
    case Nil{}:
      None{}
    case Con{r, rest}:
      Some{db.detail.row(P.pg.cols(r), ls)}

def db.detail.pair(j: List<&2, J.js.Json>) -> Maybe<&2, T.ty.Detail>:
  match j:
    case Con{d, Con{ls, rest}}:
      db.detail.of(P.pg.rows(d), ls)
    case x:
      None{}

def db.detail.got(r: Result<&2, &2, String, J.js.Json>) -> Result<&2, &2, String, Maybe<&2, T.ty.Detail>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{j}:
      Done{db.detail.pair(P.pg.cols(j))}

# an order whole: its summary, its customer, address, lines, payment
def db.detail(+cfg: P.pg.Cfg, +oid: String) -> IO(Result<&2, &2, String, Maybe<&2, T.ty.Detail>>):
  IO.bind(Result<&2, &2, String, J.js.Json>, Result<&2, &2, String, Maybe<&2, T.ty.Detail>>,
    P.pg.one(cfg, P.pg.Q{"SELECT jsonb_build_array((SELECT " ++ db.agg1(db.summary.cols() ++ ", customer_email, customer_phone, calle, numero, colonia, codigo_postal, ciudad, estado, referencias, mp_status, mp_payment_id")
      ++ " FROM orders WHERE id = $1), (SELECT " ++ db.agg("product_name, product_sku, quantity, unit_price_cents, weight_grams", "product_name") ++ " FROM order_items WHERE order_id = $2))",
      [Some{oid}, Some{oid}]}),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, T.ty.Detail>>, db.detail.got(r)))

def db.preference(+cfg: P.pg.Cfg, +oid: Nat, +pref: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE orders SET mp_preference_id = $1, payment_provider = 'mercadopago', updated_at = NOW() WHERE id = $2", [Some{pref}, db.n(oid)]})

def db.stripe.session(+cfg: P.pg.Cfg, +oid: Nat, +sid: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE orders SET stripe_session_id = $1, payment_provider = 'stripe', updated_at = NOW() WHERE id = $2", [Some{sid}, db.n(oid)]})

def db.payment(+cfg: P.pg.Cfg, +oid: Nat, +pid: String, +st: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE orders SET mp_payment_id = $1, mp_status = $2, updated_at = NOW() WHERE id = $3", [Some{pid}, Some{st}, db.n(oid)]})

# whether the provider may be asked about the order now: at most once every
# `secs` seconds per order (and the asking stamped)
def db.poll.due(+cfg: P.pg.Cfg, +oid: Nat, +secs: Nat) -> IO(Result<&2, &2, String, Bool>):
  db.any(cfg, False{}, [P.pg.Q{"WITH r AS (UPDATE orders SET mp_last_check = NOW() WHERE id = $1 AND (mp_last_check IS NULL OR mp_last_check < NOW() - make_interval(secs => $2)) RETURNING 1) SELECT count(*) FROM r",
    [db.n(oid), db.n(secs)]}])

def db.waybill(+cfg: P.pg.Cfg, +oid: String, +w: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE orders SET dhl_waybill = $1, updated_at = NOW() WHERE id = $2", [Some{w}, Some{oid}]})

# The order's states
# ------------------

type db.Move is Data:
  db.Move{from: T.ty.St, to: T.ty.St}

def db.legals() -> List<&2, db.Move>:
  [db.Move{T.ty.Created{}, T.ty.PendingPayment{}},
   db.Move{T.ty.Created{}, T.ty.Paid{}},
   db.Move{T.ty.Created{}, T.ty.Cancelled{}},
   db.Move{T.ty.PendingPayment{}, T.ty.Paid{}},
   db.Move{T.ty.PendingPayment{}, T.ty.Cancelled{}},
   db.Move{T.ty.Paid{}, T.ty.Shipped{}},
   db.Move{T.ty.Paid{}, T.ty.Cancelled{}},
   db.Move{T.ty.Shipped{}, T.ty.Completed{}}]

def db.move.eq(+a: db.Move, b: db.Move) -> Bool:
  match a b:
    case db.Move{f1, t1} db.Move{f2, t2}:
      T.ty.st.eq(f1, f2) && T.ty.st.eq(t1, t2)

def db.legal.in(ms: List<&2, db.Move>, +m: db.Move) -> Bool:
  match ms:
    case Nil{}:
      False{}
    case Con{x, rest}:
      db.move.eq(m, x) || db.legal.in(rest, m)

# the moves an order may make (legalTransitions)
def db.legal(+from: T.ty.St, +to: T.ty.St) -> Bool:
  db.legal.in(db.legals(), db.Move{from, to})

# where a state is on an order's way: made, waiting for its payment, paid,
# shipped, then completed; cancelled is the other end (PROPOSED.bend's
# `legal_forward`: every legal move goes up, so an order never comes back
# to a state it left, and is paid, so its stock taken, at most once)
def db.rank(s: T.ty.St) -> Nat:
  match s:
    case T.ty.Created{}:
      0n
    case T.ty.PendingPayment{}:
      1n
    case T.ty.Paid{}:
      2n
    case T.ty.Shipped{}:
      3n
    case T.ty.Completed{}:
      4n
    case T.ty.Cancelled{}:
      5n

def db.is.paid(s: T.ty.St) -> Bool:
  match s:
    case T.ty.Paid{}:
      True{}
    case x:
      False{}

# The move as one transaction: the state changed only if it is still
# `raw` (as stored), its event, and on entering Paid the order's stock
# taken (floored at zero, each shortfall an event, as decrementStock).
def db.move.qs(+oid: String, +raw: String, +from: T.ty.St, +to: T.ty.St, note: Maybe<&2, String>) -> List<&2, P.pg.Q>:
  List.append(&2, P.pg.Q,
    [P.pg.Q{"CREATE TEMP TABLE moved ON COMMIT DROP AS WITH u AS (UPDATE orders SET status = $1, updated_at = NOW() WHERE id = $2 AND status = $3 RETURNING id) SELECT id FROM u",
       [Some{T.ty.st.db(to)}, Some{oid}, Some{raw}]},
     P.pg.Q{"INSERT INTO order_events (order_id, from_status, to_status, note) SELECT id, $1, $2, $3 FROM moved",
       [Some{T.ty.st.db(from)}, Some{T.ty.st.db(to)}, note]}],
    Bool.pick(List<&2, P.pg.Q>, db.is.paid(to),
      [P.pg.Q{"CREATE TEMP TABLE taken ON COMMIT DROP AS SELECT i.product_id, i.quantity, i.product_name, p.stock, i.ctid AS at FROM order_items i JOIN products p ON p.id = i.product_id WHERE i.order_id IN (SELECT id FROM moved)", []},
       P.pg.Q{"UPDATE products p SET stock = p.stock - t.quantity, updated_at = NOW() FROM taken t WHERE p.id = t.product_id AND p.stock >= t.quantity", []},
       P.pg.Q{"UPDATE products p SET stock = 0, updated_at = NOW() FROM taken t WHERE p.id = t.product_id AND t.stock < t.quantity", []},
       P.pg.Q{"INSERT INTO order_events (order_id, from_status, to_status, note) SELECT $1, NULL, 'paid', 'stock insuficiente: ' || product_name FROM taken WHERE stock < quantity ORDER BY at", [Some{oid}]}],
      []))

def db.move.last() -> P.pg.Q:
  P.pg.Q{"SELECT count(*) FROM moved", []}

def db.state.row(r: List<&2, J.js.Json>) -> String:
  P.pg.text(P.pg.col(r, 0n))

def db.moved.done(ok: Result<&2, &2, String, Bool>, more: Unit -> IO(Result<&2, &2, String, Bool>)) -> IO(Result<&2, &2, String, Bool>):
  match ok:
    case Done{True{}}:
      IO.pure(Result<&2, &2, String, Bool>, Done{True{}})
    case Done{False{}}:
      more(Unit{})
    case Fail{e}:
      IO.pure(Result<&2, &2, String, Bool>, Fail{e})

def db.moved.at(legal: Bool, +cfg: P.pg.Cfg, +oid: String, +raw: String, +to: T.ty.St, +note: Maybe<&2, String>, again: Unit -> IO(Result<&2, &2, String, Bool>)) -> IO(Result<&2, &2, String, Bool>):
  match legal:
    case False{}:
      IO.pure(Result<&2, &2, String, Bool>, Done{False{}})
    case True{}:
      IO.bind(Result<&2, &2, String, Bool>, Result<&2, &2, String, Bool>,
        db.any(cfg, True{}, List.append(&2, P.pg.Q, db.move.qs(oid, raw, T.ty.st.of.db(raw), to, note), [db.move.last()])),
        ok => db.moved.done(ok, again))

def db.moved(fuel: Nat, +cfg: P.pg.Cfg, +oid: String, +to: T.ty.St, +note: Maybe<&2, String>, r: Result<&2, &2, String, Maybe<&2, String>>) -> IO(Result<&2, &2, String, Bool>):
  match fuel r:
    case 0n x:
      IO.pure(Result<&2, &2, String, Bool>, Done{False{}})
    case 1n+f Fail{e}:
      IO.pure(Result<&2, &2, String, Bool>, Fail{e})
    case 1n+f Done{None{}}:
      IO.pure(Result<&2, &2, String, Bool>, Done{False{}})
    case 1n+f Done{Some{+raw}}:
      db.moved.at(db.legal(T.ty.st.of.db(raw), to), cfg, oid, raw, to, note,
        u => IO.bind(Result<&2, &2, String, Maybe<&2, String>>, Result<&2, &2, String, Bool>,
          db.first(~String, ~db.state.row, cfg, P.pg.Q{"SELECT " ++ db.agg1("status") ++ " FROM orders WHERE id = $1", [Some{oid}]}),
          r2 => db.moved(f, cfg, oid, to, note, r2)))

# Compare-and-swap transition: whether the order moved (transition)
def db.transition(+cfg: P.pg.Cfg, +oid: String, +to: T.ty.St, +note: Maybe<&2, String>) -> IO(Result<&2, &2, String, Bool>):
  IO.bind(Result<&2, &2, String, Maybe<&2, String>>, Result<&2, &2, String, Bool>,
    db.first(~String, ~db.state.row, cfg, P.pg.Q{"SELECT " ++ db.agg1("status") ++ " FROM orders WHERE id = $1", [Some{oid}]}),
    r => db.moved(8n, cfg, oid, to, note, r))

def db.waybill.set(+cfg: P.pg.Cfg, +oid: String, +w: String) -> IO(Result<&2, &2, String, Unit>):
  db.waybill(cfg, oid, w)

# Placing an order
# ----------------

# why a cart is refused (OrderError)
type db.Why is Data:
  db.Empty{}
  db.Unknown{pid: I.in.I}
  db.Short{name: String}

# a cart's line: the product as read, and how many
type db.Got is Data:
  db.Got{p: T.ty.Product, q: I.in.I}

def db.find.at(hit: Bool, p: T.ty.Product, more: Unit -> Maybe<&2, T.ty.Product>) -> Maybe<&2, T.ty.Product>:
  match hit:
    case True{}:
      Some{p}
    case False{}:
      more(Unit{})

def db.product.id(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      id

def db.product.stock(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      stock

def db.product.name(p: T.ty.Product) -> String:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      name

def db.product.price(p: T.ty.Product) -> Nat:
  match p:
    case T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}:
      price

# the product with this id among those read
def db.find(ps: List<&2, T.ty.Product>, +pid: I.in.I) -> Maybe<&2, T.ty.Product>:
  match ps:
    case Nil{}:
      None{}
    case Con{+p, rest}:
      db.find.at(I.in.eq(I.in.of.nat(db.product.id(p)), pid), p, u => db.find(rest, pid))

def db.cart.cons(g: db.Got, r: Result<&2, &2, db.Why, List<&2, db.Got>>) -> Result<&2, &2, db.Why, List<&2, db.Got>>:
  match r:
    case Fail{w}:
      Fail{w}
    case Done{gs}:
      Done{g <> gs}

def db.cart.enough(ok: Bool, +p: T.ty.Product, +q: I.in.I, more: Unit -> Result<&2, &2, db.Why, List<&2, db.Got>>) -> Result<&2, &2, db.Why, List<&2, db.Got>>:
  match ok:
    case True{}:
      db.cart.cons(db.Got{p, q}, more(Unit{}))
    case False{}:
      Fail{db.Short{db.product.name(p)}}

def db.cart.item(m: Maybe<&2, T.ty.Product>, +pid: I.in.I, +q: I.in.I, more: Unit -> Result<&2, &2, db.Why, List<&2, db.Got>>) -> Result<&2, &2, db.Why, List<&2, db.Got>>:
  match m:
    case None{}:
      Fail{db.Unknown{pid}}
    case Some{+p}:
      db.cart.enough(I.in.le.nat(q, db.product.stock(p)), p, q, more)

def db.cart.go(items: List<&2, T.ty.Item>, +ps: List<&2, T.ty.Product>) -> Result<&2, &2, db.Why, List<&2, db.Got>>:
  match items:
    case Nil{}:
      Done{[]}
    case Con{T.ty.Item{+pid, +q}, rest}:
      db.cart.item(db.find(ps, pid), pid, q, u => db.cart.go(rest, ps))

# The cart checked against the products read (createOrder's loop): an
# empty cart is refused; else, item by item in the cart's order, the first
# whose product is not there (or not active) or has fewer in stock than
# asked says why; else each item with its product.
def db.cart.check(items: List<&2, T.ty.Item>, +ps: List<&2, T.ty.Product>) -> Result<&2, &2, db.Why, List<&2, db.Got>>:
  match items:
    case Nil{}:
      Fail{db.Empty{}}
    case Con{i, rest}:
      db.cart.go(Con{i, rest}, ps)

# a line as the providers are told it (only an order placed is: its
# quantities are positive and no more than a product's stock)
def db.got.line(g: db.Got) -> T.ty.Line:
  match g:
    case db.Got{T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}, q}:
      T.ty.Line{name, sku, Maybe.default(&2, Nat, I.in.nat(q), 0n), price, weight}

# the order's lines, as the payment providers are told them
def db.got.lines(gs: List<&2, db.Got>) -> List<&2, T.ty.Line>:
  match gs:
    case Nil{}:
      []
    case Con{g, rest}:
      db.got.line(g) <> db.got.lines(rest)

def db.mweight(m: Maybe<&2, Nat>) -> J.js.Json:
  match m:
    case None{}:
      J.js.Null{}
    case Some{w}:
      J.js.nat(w)

def db.got.json(g: db.Got) -> J.js.Json:
  match g:
    case db.Got{T.ty.Product{id, sku, slug, name, cat, brand, price, stock, weight, image, active}, q}:
      J.js.Obj{["name", "pid", "price", "q", "sku", "weight"], [J.js.Str{name}, J.js.nat(id), J.js.nat(price), I.in.json(q), J.js.Str{sku}, db.mweight(weight)]}

def db.gots.json(gs: List<&2, db.Got>) -> List<&2, J.js.Json>:
  match gs:
    case Nil{}:
      []
    case Con{g, rest}:
      db.got.json(g) <> db.gots.json(rest)

def db.ids.go(items: List<&2, T.ty.Item>) -> List<&2, String>:
  match items:
    case Nil{}:
      []
    case Con{T.ty.Item{pid, q}, rest}:
      I.in.show(pid) <> db.ids.go(rest)

# the cart's product ids as a PostgreSQL array literal
def db.ids(items: List<&2, T.ty.Item>) -> String:
  "{" ++ String.join(db.ids.go(items), ",") ++ "}"

# an order made: its id and reference
type db.Made is Data:
  db.Made{id: Nat, ref: String}

def db.placed.got(r: Result<&2, &2, String, J.js.Json>) -> Result<&2, &2, String, db.Made>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{+j}:
      Done{db.Made{P.pg.nat(P.pg.col(P.pg.cols(j), 0n)), P.pg.text(P.pg.col(P.pg.cols(j), 1n))}}

# The order, its items and its first event, in one transaction, step by
# step as createOrder takes them, so that a cart the database refuses
# leaves its sequences where Haskell's leaves them: the reference's number
# first (DIR-YYYYMMDD-NNNN: the day in UTC, at least four digits); then the
# order, its total summed as Haskell's Int sums (modulo 2^64) and its id
# taken only when that total fits its column (else the statement fails
# before, as postgresql-simple's literal does); then the items (a quantity
# below one, or past an int, fails here, the order's id taken); then the
# event. Its id and reference.
def db.order.insert(+cfg: P.pg.Cfg, c: T.ty.Checkout, +gs: List<&2, db.Got>) -> IO(Result<&2, &2, String, db.Made>):
  match c:
    case T.ty.Checkout{name, email, phone, T.ty.Addr{calle, numero, colonia, cp, ciudad, estado, refs}, items, provider}:
      IO.bind(Result<&2, &2, String, J.js.Json>, Result<&2, &2, String, db.Made>,
        P.pg.run(cfg, True{}, [
          P.pg.Q{"DO $$ BEGIN PERFORM set_config('directo.ref', nextval('order_ref_seq')::int::text, true); END $$", []},
          P.pg.Q{"INSERT INTO orders (id, order_ref, status, customer_name, customer_email, customer_phone, calle, numero, colonia, codigo_postal, ciudad, estado, referencias, total_cents) SELECT CASE WHEN t.v BETWEEN -2147483648 AND 2147483647 THEN nextval('orders_id_seq') END, 'DIR-' || to_char(now() AT TIME ZONE 'UTC', 'YYYYMMDD') || '-' || CASE WHEN length(r.n) >= 4 THEN r.n ELSE lpad(r.n, 4, '0') END, 'created', $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, t.v::int FROM (SELECT current_setting('directo.ref') AS n) r, (SELECT CASE WHEN w >= 9223372036854775808 THEN w - 18446744073709551616 ELSE w END AS v FROM (SELECT mod(mod(sum(x.price::numeric * x.q), 18446744073709551616) + 18446744073709551616, 18446744073709551616) AS w FROM jsonb_to_recordset($11::jsonb) AS x(price int, q numeric)) s) t",
            [Some{name}, Some{email}, Some{phone}, Some{calle}, Some{numero}, Some{colonia}, Some{cp}, Some{ciudad}, Some{estado}, refs,
             Some{J.js.show(J.js.Arr{db.gots.json(gs)})}]},
          P.pg.Q{"INSERT INTO order_items (order_id, product_id, quantity, unit_price_cents, product_name, product_sku, weight_grams) SELECT currval('orders_id_seq'), x.pid, x.q, x.price, x.name, x.sku, x.weight FROM jsonb_to_recordset($1::jsonb) AS x(pid bigint, q int, price int, name text, sku text, weight int)",
            [Some{J.js.show(J.js.Arr{db.gots.json(gs)})}]},
          P.pg.Q{"INSERT INTO order_events (order_id, from_status, to_status, note) VALUES (currval('orders_id_seq'), NULL, 'created', 'pedido creado')", []},
          P.pg.Q{"SELECT jsonb_build_array(id, order_ref) FROM orders WHERE id = currval('orders_id_seq')", []}]),
        r => IO.pure(Result<&2, &2, String, db.Made>, db.placed.got(r)))

# A cart's outcome: refused (why), or placed (its id, reference, lines), or
# the database failed
type db.Placed is Data:
  db.Refused{why: db.Why}
  db.Placed{id: Nat, ref: String, lines: List<&2, T.ty.Line>}
  db.Broke{err: String}

def db.placed(r: Result<&2, &2, String, db.Made>, lines: List<&2, T.ty.Line>) -> db.Placed:
  match r:
    case Fail{e}:
      db.Broke{e}
    case Done{db.Made{id, ref}}:
      db.Placed{id, ref, lines}

def db.checked(+cfg: P.pg.Cfg, c: T.ty.Checkout, r: Result<&2, &2, db.Why, List<&2, db.Got>>) -> IO(db.Placed):
  match r:
    case Fail{w}:
      IO.pure(db.Placed, db.Refused{w})
    case Done{+gs}:
      IO.bind(Result<&2, &2, String, db.Made>, db.Placed, db.order.insert(cfg, c, gs),
        x => IO.pure(db.Placed, db.placed(x, db.got.lines(gs))))

def db.cart.read(+cfg: P.pg.Cfg, c: T.ty.Checkout, items: List<&2, T.ty.Item>, r: Result<&2, &2, String, List<&2, T.ty.Product>>) -> IO(db.Placed):
  match r:
    case Fail{e}:
      IO.pure(db.Placed, db.Broke{e})
    case Done{+ps}:
      db.checked(cfg, c, db.cart.check(items, ps))

def db.checkout.items(c: T.ty.Checkout) -> List<&2, T.ty.Item>:
  match c:
    case T.ty.Checkout{n, e, p, a, items, pr}:
      items

# createOrder: the cart checked, then the order placed (stock is checked,
# not reserved; it is taken when the order is paid)
def db.order.create(+cfg: P.pg.Cfg, +c: T.ty.Checkout) -> IO(db.Placed):
  IO.bind(Result<&2, &2, String, List<&2, T.ty.Product>>, db.Placed,
    db.list(~T.ty.Product, ~db.product, cfg, P.pg.Q{"SELECT " ++ db.agg1(db.product.cols()) ++ " FROM products WHERE id = ANY($1::bigint[]) AND active", [Some{db.ids(db.checkout.items(c))}]}),
    r => db.cart.read(cfg, c, db.checkout.items(c), r))

# The guía DHL
# ------------

# a line's weight, or 500 g when none was recorded, times its quantity
def db.line.grams(l: T.ty.Line) -> Nat:
  match l:
    case T.ty.Line{n, s, q, p, w}:
      Nat.mul(Maybe.default(&2, Nat, w, 500n), q)

def db.grams(ls: List<&2, T.ty.Line>) -> Nat:
  match ls:
    case Nil{}:
      0n
    case Con{l, rest}:
      Nat.add(db.line.grams(l), db.grams(rest))

# The sheet for an order (guiaFor)
def db.guia.of(d: T.ty.Detail) -> T.ty.Guia:
  match d:
    case T.ty.Detail{T.ty.Summary{id, ref, st, customer, total, waybill, created}, e, phone, a, +ls, ms, mp}:
      T.ty.Guia{ref, customer, phone, a, ls, db.grams(ls), total}

def db.guia.got(r: Result<&2, &2, String, Maybe<&2, T.ty.Detail>>) -> Result<&2, &2, String, Maybe<&2, T.ty.Guia>>:
  match r:
    case Fail{e}:
      Fail{e}
    case Done{None{}}:
      Done{None{}}
    case Done{Some{d}}:
      Done{Some{db.guia.of(d)}}

def db.guia(+cfg: P.pg.Cfg, +oid: String) -> IO(Result<&2, &2, String, Maybe<&2, T.ty.Guia>>):
  IO.bind(Result<&2, &2, String, Maybe<&2, T.ty.Detail>>, Result<&2, &2, String, Maybe<&2, T.ty.Guia>>, db.detail(cfg, oid),
    r => IO.pure(Result<&2, &2, String, Maybe<&2, T.ty.Guia>>, db.guia.got(r)))

# Admin sessions
# --------------

def db.session.add(+cfg: P.pg.Cfg, +token: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"INSERT INTO admin_sessions (token) VALUES ($1)", [Some{token}]})

# whether the token is an admin session of the last 24 hours
def db.session.live(+cfg: P.pg.Cfg, +token: String) -> IO(Result<&2, &2, String, Bool>):
  db.any(cfg, False{}, [P.pg.Q{"SELECT count(*) FROM admin_sessions WHERE token = $1 AND created_at > NOW() - interval '24 hours'", [Some{token}]}])

def db.session.drop(+cfg: P.pg.Cfg, +token: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"DELETE FROM admin_sessions WHERE token = $1", [Some{token}]})

# Customer accounts (social sign-in)
# ----------------------------------

# a user by (provider, subject), made or refreshed; its id
def db.user.upsert(+cfg: P.pg.Cfg, +provider: String, +subject: String, +email: String, +name: String) -> IO(Result<&2, &2, String, Nat>):
  db.count(cfg, False{}, [P.pg.Q{"WITH r AS (INSERT INTO users (provider, provider_subject, email, name) VALUES ($1,$2,$3,$4) ON CONFLICT (provider, provider_subject) DO UPDATE SET email = EXCLUDED.email, name = EXCLUDED.name RETURNING id) SELECT id FROM r",
    [Some{provider}, Some{subject}, Some{email}, Some{name}]}])

def db.user.session.add(+cfg: P.pg.Cfg, +token: String, +uid: Nat) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"INSERT INTO user_sessions (token, user_id) VALUES ($1, $2)", [Some{token}, db.n(uid)]})

type db.Me is Data:
  db.Me{uid: Nat, user: T.ty.User}

def db.me.r(+r: List<&2, J.js.Json>) -> db.Me:
  db.Me{P.pg.nat(P.pg.col(r, 0n)), T.ty.User{P.pg.text(P.pg.col(r, 1n)), P.pg.text(P.pg.col(r, 2n))}}

def db.me(r: List<&2, J.js.Json>) -> db.Me:
  db.me.r(r)

# the customer of a (30-day) session
def db.user.session(+cfg: P.pg.Cfg, +token: String) -> IO(Result<&2, &2, String, Maybe<&2, db.Me>>):
  db.first(~db.Me, ~db.me, cfg, P.pg.Q{"SELECT " ++ db.agg1("u.id, u.name, u.email") ++ " FROM user_sessions s JOIN users u ON u.id = s.user_id WHERE s.token = $1 AND s.created_at > NOW() - interval '30 days'", [Some{token}]})

def db.user.session.drop(+cfg: P.pg.Cfg, +token: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"DELETE FROM user_sessions WHERE token = $1", [Some{token}]})

def db.order.user(+cfg: P.pg.Cfg, +oid: Nat, +uid: Nat) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE orders SET user_id = $1 WHERE id = $2", [db.n(uid), db.n(oid)]})

# Contact messages
# ----------------

def db.contact.add(+cfg: P.pg.Cfg, c: T.ty.Contact) -> IO(Result<&2, &2, String, Unit>):
  match c:
    case T.ty.Contact{n, e, p, m}:
      db.exec(cfg, P.pg.Q{"INSERT INTO contact_messages (name, email, phone, message) VALUES ($1,$2,$3,$4)", [Some{n}, Some{e}, Some{p}, Some{m}]})

def db.message.r(+r: List<&2, J.js.Json>) -> T.ty.Message:
  T.ty.Message{P.pg.nat(P.pg.col(r, 0n)), P.pg.text(P.pg.col(r, 1n)), P.pg.text(P.pg.col(r, 2n)), P.pg.text(P.pg.col(r, 3n)),
    P.pg.text(P.pg.col(r, 4n)), P.pg.time(P.pg.text(P.pg.col(r, 5n))), P.pg.mtime(P.pg.col(r, 6n))}

def db.message(r: List<&2, J.js.Json>) -> T.ty.Message:
  db.message.r(r)

# the newest 500
def db.messages(+cfg: P.pg.Cfg) -> IO(Result<&2, &2, String, List<&2, T.ty.Message>>):
  db.list(~T.ty.Message, ~db.message, cfg, P.pg.Q{"SELECT coalesce(jsonb_agg(j ORDER BY c DESC), '[]') FROM (SELECT jsonb_build_array(id, name, email, phone, message, "
    ++ db.ts("created_at") ++ ", " ++ db.ts("read_at") ++ ") AS j, created_at AS c FROM contact_messages ORDER BY created_at DESC LIMIT 500) m", []})

def db.message.read(+cfg: P.pg.Cfg, +mid: String) -> IO(Result<&2, &2, String, Unit>):
  db.exec(cfg, P.pg.Q{"UPDATE contact_messages SET read_at = NOW() WHERE id = $1 AND read_at IS NULL", [Some{mid}]})

# Customers (the admin's view)
# ----------------------------

def db.customer.r(+r: List<&2, J.js.Json>) -> T.ty.Customer:
  T.ty.Customer{P.pg.text(P.pg.col(r, 0n)), P.pg.text(P.pg.col(r, 1n)), P.pg.text(P.pg.col(r, 2n)), P.pg.bool(P.pg.col(r, 3n)),
    P.pg.nat(P.pg.col(r, 4n)), P.pg.nat(P.pg.col(r, 5n)), P.pg.time(P.pg.text(P.pg.col(r, 6n)))}

def db.customer(r: List<&2, J.js.Json>) -> T.ty.Customer:
  db.customer.r(r)

# customers aggregated from their orders by email; cancelled orders count
# toward the history but not toward the money spent
def db.customers(+cfg: P.pg.Cfg) -> IO(Result<&2, &2, String, List<&2, T.ty.Customer>>):
  db.list(~T.ty.Customer, ~db.customer, cfg, P.pg.Q{"SELECT coalesce(jsonb_agg(j ORDER BY m DESC), '[]') FROM (SELECT jsonb_build_array(o.customer_email, (array_agg(o.customer_name ORDER BY o.created_at DESC))[1], (array_agg(o.customer_phone ORDER BY o.created_at DESC))[1], bool_or(o.user_id IS NOT NULL), count(*)::int, coalesce(sum(o.total_cents) FILTER (WHERE o.status IN ('paid','shipped','completed')), 0)::int, "
    ++ db.ts("max(o.created_at)") ++ ") AS j, max(o.created_at) AS m FROM orders o GROUP BY o.customer_email) c", []})
