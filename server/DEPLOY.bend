# The laws of a deploy that keeps directo up (Deploy.bend). Each is an open
# claim until DEPLOY_PROOF.bend proves it: `bend DEPLOY_PROOF.bend
# --verdict`. DEPLOY_FALSE.bend is a false one, which the check must refuse.

import Base
import ./Deploy.bend as D

# The roll: what directo-roll does at each look at the two instances
# ------------------------------------------------------------------

# A restart never takes the site down: while the restarted instance is
# down, the site is up exactly when it was up before the restart (the other
# instance answers, or neither did).
law roll_keeps_serving:
  for +a: D.Inst
  for +b: D.Inst
  {D.Roll.during(D.Roll.next(a, b), a, b) == D.Roll.serving(a, b) : Bool}

# One instance at a time: nothing is restarted while a restarted instance
# is not up yet.
law roll_one_at_a_time:
  for +a: D.Inst
  for +b: D.Inst
  {Bool.and(D.Roll.restarts(D.Roll.next(a, b)), Bool.or(D.Roll.coming(a), D.Roll.coming(b))) == False{} : Bool}

# No restart for nothing: an instance already on the release is not
# restarted.
law roll_no_restart_again:
  for +a: D.Inst
  for +b: D.Inst
  {D.Roll.again(D.Roll.next(a, b), a, b) == False{} : Bool}

# Done exactly when both instances run the release and answer.
law roll_done_iff:
  for +a: D.Inst
  for +b: D.Inst
  {D.Roll.is_done(D.Roll.next(a, b)) == D.Roll.finished(a, b) : Bool}

# While both instances answer, the roll does not wait: it restarts one, or
# it is done.
law roll_moves:
  for af: Bool
  for bf: Bool
  {D.Roll.is_wait(D.Roll.next(D.Inst{True{}, af}, D.Inst{True{}, bf})) == False{} : Bool}

# From any state where the site is up, on a machine where every restart
# works, the roll is done within 8 looks, and the site is up at each.
law roll_converges:
  for +a: D.Inst
  for +b: D.Inst
  {Bool.or(Bool.not(D.Roll.serving(a, b)), D.Roll.sim(8n, a, b)) == True{} : Bool}

# The migrations gate
# -------------------

# The contracts of statements are found one statement at a time: those of
# two lists are those of each, in order.
law gate_app:
  for xs: List<&2, String>
  for +ys: List<&2, String>
  {D.Gate.bad(D.Gate.app(xs, ys)) == D.Gate.app(D.Gate.bad(xs), D.Gate.bad(ys)) : List<&2, String>}

# V007__prune.sql, as it is: both of its statements are refused.
law gate_v007:
  {D.Gate.refused("V007__prune.sql", "-- Columns nothing reads: products.description was always '' and\n-- users.picture was stored but never shown.\nALTER TABLE products DROP COLUMN description;\nALTER TABLE users DROP COLUMN picture;\n") == ["V007__prune.sql: alter table products drop column description", "V007__prune.sql: alter table users drop column picture"] : List<&2, String>}

# A nullable column added (V003's, as written there) is an expansion.
law gate_add_column:
  {D.Gate.refused("V003__users.sql", "ALTER TABLE orders ADD COLUMN user_id BIGINT REFERENCES users(id);") == [] : List<&2, String>}

# A column made NOT NULL (V004's last statement) is a contract; a NOT NULL
# column added with a default is not.
law gate_set_not_null:
  {D.Gate.contract("alter table products alter column slug set not null") == True{} : Bool}

law gate_not_null_default:
  {D.Gate.contract("alter table orders add column note text not null default ''") == False{} : Bool}

# A comment is not read: a contract's words after "--" refuse nothing.
law gate_comment:
  {D.Gate.stmts("CREATE INDEX i ON orders (id); -- DROP TABLE orders\n") == ["create index i on orders (id)"] : List<&2, String>}

# The migrations a release brings: those the old one did not have.
law gate_new:
  {D.Gate.new(["V005__contact_messages.sql", "V006__stripe.sql", "V007__prune.sql"], ["V005__contact_messages.sql", "V006__stripe.sql"]) == ["V007__prune.sql"] : List<&2, String>}

# A contract the old release announced (holds back, the same text) ships;
# one it did not is refused.
law gate_v007_announced:
  {D.Gate.judge(True{}, "V007__prune.sql", "ALTER TABLE products DROP COLUMN description;") == [] : List<&2, String>}

law gate_v007_unannounced:
  {D.Gate.judge(False{}, "V007__prune.sql", "ALTER TABLE products DROP COLUMN description;") == ["V007__prune.sql: alter table products drop column description"] : List<&2, String>}
