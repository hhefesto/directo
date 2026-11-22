{-# OPTIONS_GHC -Wno-orphans #-}
-- | All SQL. Rows map onto the shared wire types through their 'Generic'
-- instances, so every column list below is in record-field order.
module Db
  ( initDb
  , listProducts
  , listAllProducts
  , insertProduct
  , updateProduct
  , deactivateProduct
  , OrderError(..)
  , createOrder
  , orderByRef
  , orderIdByStripeSession
  , listOrders
  , getOrderDetail
  , setPreference
  , setStripeSession
  , recordPayment
  , pollDue
  , transition
  , setWaybill
  , guiaFor
  , insertSession
  , sessionExists
  , deleteSession
  , upsertUser
  , insertUserSession
  , userForSession
  , deleteUserSession
  , attachOrderUser
  , listOrdersForUser
  , insertContactMessage
  , listContactMessages
  , markMessageRead
  , listCustomers
  , listOrdersForEmail
  ) where

import           Control.Exception                    (Exception, throwIO)
import           Control.Monad                        (forM, forM_, void, when)
import qualified Data.ByteString.Char8                as BC8
import           Data.Int                             (Int64)
import           Data.Maybe                           (fromMaybe, listToMaybe)
import           Data.Text                            (Text)
import           Data.Traversable                     (for)
import           Database.PostgreSQL.Simple
import           Database.PostgreSQL.Simple.FromField (FromField (..))
import           Database.PostgreSQL.Simple.ToField   (ToField (..))
import           System.Environment                   (lookupEnv)
import           System.Exit                          (die)

import           Directo.Types
import qualified OrderRef

instance FromField Category    where fromField f d = fromMaybe Otros   . categoryFromText    <$> fromField f d
instance FromField OrderStatus where fromField f d = fromMaybe Created . orderStatusFromText <$> fromField f d
instance ToField   Category    where toField = toField . tshow
instance ToField   OrderStatus where toField = toField . orderStatusToText

instance FromRow Product
instance FromRow OrderSummary
instance FromRow OrderLine
instance FromRow ShippingAddress
instance FromRow ContactMessage
instance FromRow CustomerSummary
instance ToRow   ProductInput
instance ToRow   ShippingAddress
instance ToRow   ContactReq

initDb :: IO Connection
initDb = lookupEnv "DATABASE_URL"
  >>= maybe (die "DATABASE_URL is not set") (connectPostgreSQL . BC8.pack)

-- ── products ────────────────────────────────────────────────────────────

productColumns :: Query
productColumns = "id, sku, slug, name, category, brand, price_cents, stock, weight_grams, image_url, active"

listProducts, listAllProducts :: Connection -> IO [Product]
listProducts    conn = query_ conn ("SELECT " <> productColumns <> " FROM products WHERE active ORDER BY name")
listAllProducts conn = query_ conn ("SELECT " <> productColumns <> " FROM products ORDER BY name")

insertProduct :: Connection -> ProductInput -> IO Product
insertProduct conn p = do
  [created] <- query conn
    ("INSERT INTO products (sku, slug, name, category, brand, price_cents, stock, weight_grams, image_url, active) \
     \VALUES (?,?,?,?,?,?,?,?,?,?) RETURNING " <> productColumns) p
  pure created

updateProduct :: Connection -> Int64 -> ProductInput -> IO (Maybe Product)
updateProduct conn pid p = listToMaybe <$> query conn
  ("UPDATE products SET sku=?, slug=?, name=?, category=?, brand=?, price_cents=?, \
   \stock=?, weight_grams=?, image_url=?, active=?, updated_at=NOW() \
   \WHERE id=? RETURNING " <> productColumns) (p :. Only pid)

deactivateProduct :: Connection -> Int64 -> IO ()
deactivateProduct conn pid = void $ execute conn
  "UPDATE products SET active = FALSE, updated_at = NOW() WHERE id = ?" (Only pid)

-- ── orders ──────────────────────────────────────────────────────────────

data OrderError
  = EmptyCart
  | UnknownProduct Int64
  | OutOfStock Text        -- ^ product name
  deriving Show
instance Exception OrderError

-- | Validate the cart, snapshot prices, and insert the order atomically.
-- Stock is checked (not reserved); it is decremented on the Paid transition.
createOrder :: Connection -> CheckoutReq -> IO (Int64, Text, [OrderLine])
createOrder conn req = withTransaction conn $ do
  when (null (items req)) (throwIO EmptyCart)
  cart <- forM (items req) $ \ci -> do
    ps <- query conn ("SELECT " <> productColumns <> " FROM products WHERE id = ? AND active") (Only (ciProductId ci))
    case ps of
      [p] | stock p >= ciQuantity ci -> pure (p, ciQuantity ci)
          | otherwise               -> throwIO (OutOfStock (name p))
      _ -> throwIO (UnknownProduct (ciProductId ci))
  let total = sum [ priceCents p * q | (p, q) <- cart ]
  ref <- OrderRef.newOrderRef conn
  [Only oid] <- query conn
    "INSERT INTO orders (order_ref, status, customer_name, customer_email, customer_phone, \
    \calle, numero, colonia, codigo_postal, ciudad, estado, referencias, total_cents) \
    \VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?) RETURNING id"
    ((ref, Created, customerName req, customerEmail req, customerPhone req) :. address req :. Only total)
  forM_ cart $ \(p, q) -> execute conn
    "INSERT INTO order_items (order_id, product_id, quantity, unit_price_cents, product_name, product_sku, weight_grams) \
    \VALUES (?,?,?,?,?,?,?)"
    (oid, productId p, q, priceCents p, name p, sku p, weightGrams p)
  void $ execute conn
    "INSERT INTO order_events (order_id, from_status, to_status, note) VALUES (?, NULL, ?, 'pedido creado')"
    (oid, Created)
  pure (oid, ref, [ OrderLine (name p) (sku p) q (priceCents p) (weightGrams p) | (p, q) <- cart ])

-- | Id, status and payment handle of the order with this reference.
orderByRef :: Connection -> Text -> IO (Maybe (Int64, OrderStatus, Maybe Text, Maybe Text))
orderByRef conn ref = listToMaybe <$> query conn
  "SELECT id, status, payment_provider, stripe_session_id FROM orders WHERE order_ref = ?" (Only ref)

-- | Resolve a Stripe Checkout Session back to our order.
orderIdByStripeSession :: Connection -> Text -> IO (Maybe Int64)
orderIdByStripeSession conn sid = fmap fromOnly . listToMaybe <$> query conn
  "SELECT id FROM orders WHERE stripe_session_id = ?" (Only sid)

summaryColumns :: Query
summaryColumns = "id, order_ref, status, customer_name, total_cents, dhl_waybill, created_at"

listOrders :: Connection -> Maybe OrderStatus -> IO [OrderSummary]
listOrders conn mSt = query conn
  ("SELECT " <> summaryColumns <> " FROM orders WHERE ? IS NULL OR status = ? ORDER BY created_at DESC")
  (mSt, mSt)

getOrderDetail :: Connection -> Int64 -> IO (Maybe OrderDetail)
getOrderDetail conn oid = do
  rows <- query conn
    ("SELECT " <> summaryColumns <> ", customer_email, customer_phone, \
     \calle, numero, colonia, codigo_postal, ciudad, estado, referencias, mp_status, mp_payment_id \
     \FROM orders WHERE id = ?") (Only oid)
  for (listToMaybe rows) $ \(s :. (email, phone) :. addr :. (mpSt, mpPay)) -> do
    ls <- query conn
      "SELECT product_name, product_sku, quantity, unit_price_cents, weight_grams \
      \FROM order_items WHERE order_id = ? ORDER BY product_name" (Only oid)
    pure (OrderDetail s email phone addr ls mpSt mpPay)

setPreference, setStripeSession :: Connection -> Int64 -> Text -> IO ()
setPreference conn oid prefId = void $ execute conn
  "UPDATE orders SET mp_preference_id = ?, payment_provider = 'mercadopago', updated_at = NOW() WHERE id = ?"
  (prefId, oid)
setStripeSession conn oid sid = void $ execute conn
  "UPDATE orders SET stripe_session_id = ?, payment_provider = 'stripe', updated_at = NOW() WHERE id = ?"
  (sid, oid)

recordPayment :: Connection -> Int64 -> Text -> Text -> IO ()
recordPayment conn oid paymentId mpStatus = void $ execute conn
  "UPDATE orders SET mp_payment_id = ?, mp_status = ?, updated_at = NOW() WHERE id = ?"
  (paymentId, mpStatus, oid)

-- | Rate-limit provider polling: True (and stamps the check) at most once
-- every @seconds@ per order.
pollDue :: Connection -> Int64 -> Int -> IO Bool
pollDue conn oid seconds = (> 0) <$> execute conn
  "UPDATE orders SET mp_last_check = NOW() WHERE id = ? \
  \AND (mp_last_check IS NULL OR mp_last_check < NOW() - make_interval(secs => ?))"
  (oid, seconds)

-- ── state machine ───────────────────────────────────────────────────────

legalTransitions :: [(OrderStatus, OrderStatus)]
legalTransitions =
  [ (Created,        PendingPayment)
  , (Created,        Paid)            -- dev mode / manual charge
  , (Created,        Cancelled)
  , (PendingPayment, Paid)
  , (PendingPayment, Cancelled)
  , (Paid,           Shipped)
  , (Paid,           Cancelled)
  , (Shipped,        Completed)
  ]

-- | Compare-and-swap transition. On entry to Paid, decrement stock for the
-- order's items in the same transaction (floored: a real payment is never
-- blocked by a stock discrepancy; the shortfall is recorded as an event).
transition :: Connection -> Int64 -> OrderStatus -> Maybe Text -> IO Bool
transition conn oid to note = withTransaction conn $ do
  rows <- query conn "SELECT status FROM orders WHERE id = ? FOR UPDATE" (Only oid)
  case rows of
    [Only from] | (from, to) `elem` legalTransitions -> do
      void $ execute conn "UPDATE orders SET status = ?, updated_at = NOW() WHERE id = ?" (to, oid)
      void $ execute conn
        "INSERT INTO order_events (order_id, from_status, to_status, note) VALUES (?,?,?,?)"
        (oid, from, to, note)
      when (to == Paid) (decrementStock conn oid)
      pure True
    _ -> pure False

decrementStock :: Connection -> Int64 -> IO ()
decrementStock conn oid = do
  itemRows <- query conn "SELECT product_id, quantity, product_name FROM order_items WHERE order_id = ?" (Only oid)
  forM_ itemRows $ \(pid :: Int64, q :: Int, pname :: Text) -> do
    n <- execute conn
      "UPDATE products SET stock = stock - ?, updated_at = NOW() WHERE id = ? AND stock >= ?" (q, pid, q)
    -- not enough stock: floor at zero and leave an audit note
    when (n == 0) $ do
      void $ execute conn "UPDATE products SET stock = 0, updated_at = NOW() WHERE id = ?" (Only pid)
      void $ execute conn
        "INSERT INTO order_events (order_id, from_status, to_status, note) VALUES (?, NULL, ?, ?)"
        (oid, Paid, "stock insuficiente: " <> pname)

setWaybill :: Connection -> Int64 -> Text -> IO ()
setWaybill conn oid waybill = void $ execute conn
  "UPDATE orders SET dhl_waybill = ?, updated_at = NOW() WHERE id = ?" (waybill, oid)

-- ── guía DHL ────────────────────────────────────────────────────────────

-- | Weight estimate for items without a recorded weight.
fallbackWeightGrams :: Int
fallbackWeightGrams = 500

guiaFor :: Connection -> Int64 -> IO (Maybe GuiaDhl)
guiaFor conn oid = fmap sheet <$> getOrderDetail conn oid
  where
    sheet d = GuiaDhl
      { gReference          = osRef (odSummary d)
      , gRecipientName      = osCustomer (odSummary d)
      , gRecipientPhone     = odPhone d
      , gRecipientAddress   = odAddress d
      , gItems              = odLines d
      , gTotalWeightGrams   = sum [ fromMaybe fallbackWeightGrams (olWeightGrams l) * olQuantity l | l <- odLines d ]
      , gDeclaredValueCents = osTotalCents (odSummary d)
      }

-- ── admin sessions ──────────────────────────────────────────────────────

insertSession :: Connection -> Text -> IO ()
insertSession conn token = void $ execute conn "INSERT INTO admin_sessions (token) VALUES (?)" (Only token)

sessionExists :: Connection -> Text -> IO Bool
sessionExists conn token = not . null <$> (query conn
  "SELECT 1 FROM admin_sessions WHERE token = ? AND created_at > NOW() - interval '24 hours'" (Only token)
  :: IO [Only Int])

deleteSession :: Connection -> Text -> IO ()
deleteSession conn token = void $ execute conn "DELETE FROM admin_sessions WHERE token = ?" (Only token)

-- ── customer accounts (social login) ────────────────────────────────────

-- | Insert or refresh a user identified by (provider, subject); returns id.
upsertUser :: Connection -> Text -> Text -> Text -> Text -> IO Int64
upsertUser conn provider subject email uname = do
  [Only uid] <- query conn
    "INSERT INTO users (provider, provider_subject, email, name) VALUES (?,?,?,?) \
    \ON CONFLICT (provider, provider_subject) DO UPDATE SET email = EXCLUDED.email, name = EXCLUDED.name \
    \RETURNING id" (provider, subject, email, uname)
  pure uid

insertUserSession :: Connection -> Text -> Int64 -> IO ()
insertUserSession conn token uid = void $ execute conn
  "INSERT INTO user_sessions (token, user_id) VALUES (?, ?)" (token, uid)

-- | Resolve a (30-day) customer session to (userId, info).
userForSession :: Connection -> Text -> IO (Maybe (Int64, UserInfo))
userForSession conn token = listToMaybe . map (\(uid, n, e) -> (uid, UserInfo n e)) <$> query conn
  "SELECT u.id, u.name, u.email FROM user_sessions s JOIN users u ON u.id = s.user_id \
  \WHERE s.token = ? AND s.created_at > NOW() - interval '30 days'" (Only token)

deleteUserSession :: Connection -> Text -> IO ()
deleteUserSession conn token = void $ execute conn "DELETE FROM user_sessions WHERE token = ?" (Only token)

attachOrderUser :: Connection -> Int64 -> Int64 -> IO ()
attachOrderUser conn oid uid = void $ execute conn "UPDATE orders SET user_id = ? WHERE id = ?" (uid, oid)

listOrdersForUser :: Connection -> Int64 -> IO [OrderSummary]
listOrdersForUser conn uid = query conn
  ("SELECT " <> summaryColumns <> " FROM orders WHERE user_id = ? ORDER BY created_at DESC") (Only uid)

-- ── contact messages ────────────────────────────────────────────────────

insertContactMessage :: Connection -> ContactReq -> IO ()
insertContactMessage conn = void . execute conn
  "INSERT INTO contact_messages (name, email, phone, message) VALUES (?,?,?,?)"

listContactMessages :: Connection -> IO [ContactMessage]
listContactMessages conn = query_ conn
  "SELECT id, name, email, phone, message, created_at, read_at FROM contact_messages ORDER BY created_at DESC LIMIT 500"

markMessageRead :: Connection -> Int64 -> IO ()
markMessageRead conn mid = void $ execute conn
  "UPDATE contact_messages SET read_at = NOW() WHERE id = ? AND read_at IS NULL" (Only mid)

-- ── customers (admin view) ──────────────────────────────────────────────

-- | Customers aggregated from their orders, keyed by email. Cancelled
-- orders count toward history but not toward money spent.
listCustomers :: Connection -> IO [CustomerSummary]
listCustomers conn = query_ conn
  "SELECT o.customer_email, \
  \       (array_agg(o.customer_name ORDER BY o.created_at DESC))[1], \
  \       (array_agg(o.customer_phone ORDER BY o.created_at DESC))[1], \
  \       bool_or(o.user_id IS NOT NULL), \
  \       count(*)::int, \
  \       coalesce(sum(o.total_cents) FILTER (WHERE o.status IN ('paid','shipped','completed')), 0)::int, \
  \       max(o.created_at) \
  \FROM orders o GROUP BY o.customer_email ORDER BY max(o.created_at) DESC"

listOrdersForEmail :: Connection -> Text -> IO [OrderSummary]
listOrdersForEmail conn email = query conn
  ("SELECT " <> summaryColumns <> " FROM orders WHERE customer_email = ? ORDER BY created_at DESC") (Only email)
