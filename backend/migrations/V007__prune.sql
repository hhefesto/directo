-- Columns nothing reads: products.description was always '' and
-- users.picture was stored but never shown.
ALTER TABLE products DROP COLUMN description;
ALTER TABLE users DROP COLUMN picture;
