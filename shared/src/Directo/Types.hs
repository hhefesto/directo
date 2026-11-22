-- | Wire types shared between the directo backend and frontends.
--
-- Every type here crosses the HTTP boundary as JSON, so both ends must
-- be compiled against the same version of this module (guaranteed by the
-- shared package). Plain 'Generic' deriving only — no TH — so the module
-- builds identically on native GHC and the JS backend.
module Directo.Types
  ( Category(..)
  , allCategories
  , categoryLabel
  , categoryFromText
  , Product(..)
  , ProductInput(..)
  , CartItem(..)
  , ShippingAddress(..)
  , CheckoutReq(..)
  , CheckoutResp(..)
  , OrderStatus(..)
  , orderStatusLabel
  , orderStatusFromText
  , orderStatusToText
  , OrderSummary(..)
  , OrderLine(..)
  , OrderDetail(..)
  , GuiaDhl(..)
  , LoginRequest(..)
  , ShipReq(..)
  , UserInfo(..)
  , AuthConfig(..)
  , PaymentConfig(..)
  , ContactReq(..)
  , ContactMessage(..)
  , CustomerSummary(..)
  , Store(..)
  , store
  , centsToMxn
  , tshow
  , nonEmpty
  ) where

import           Data.Aeson   (FromJSON, ToJSON)
import           Data.Int     (Int64)
import           Data.Text    (Text)
import qualified Data.Text    as T
import           Data.Time    (UTCTime)
import           GHC.Generics (Generic)

-- | The nine catalog categories of the Querétaro store.
data Category
  = Lavadoras
  | Secadoras
  | Refrigeradores
  | Licuadoras
  | Cocina
  | AiresAcondicionados
  | Extractores
  | MotoresYBombas
  | Otros
  deriving (Show, Eq, Ord, Enum, Bounded, Generic, ToJSON, FromJSON)

allCategories :: [Category]
allCategories = [minBound .. maxBound]

categoryLabel :: Category -> Text
categoryLabel = \case
  AiresAcondicionados -> "Aires Acondicionados"
  MotoresYBombas      -> "Motores y Bombas"
  c                   -> tshow c

-- | Inverse of 'categoryLabel'; also accepts the constructor name, which
-- is what the database column stores.
categoryFromText :: Text -> Maybe Category
categoryFromText t =
  lookup t [ (k, c) | c <- allCategories, k <- [categoryLabel c, tshow c] ]

data Product = Product
  { productId   :: Int64
  , sku         :: Text
  , slug        :: Text       -- ^ URL identity, e.g. "bomba-de-desague-whirlpool-vmw"
  , name        :: Text
  , category    :: Category
  , brand       :: Text
  , priceCents  :: Int        -- ^ MXN centavos
  , stock       :: Int
  , weightGrams :: Maybe Int
  , imageUrl    :: Maybe Text
  , active      :: Bool
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | Admin create/update payload ('productId' is taken from the URL).
data ProductInput = ProductInput
  { piSku         :: Text
  , piSlug        :: Text
  , piName        :: Text
  , piCategory    :: Category
  , piBrand       :: Text
  , piPriceCents  :: Int
  , piStock       :: Int
  , piWeightGrams :: Maybe Int
  , piImageUrl    :: Maybe Text
  , piActive      :: Bool
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data CartItem = CartItem
  { ciProductId :: Int64
  , ciQuantity  :: Int
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data ShippingAddress = ShippingAddress
  { calle        :: Text
  , numero       :: Text
  , colonia      :: Text
  , codigoPostal :: Text
  , ciudad       :: Text
  , estado       :: Text
  , referencias  :: Maybe Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data CheckoutReq = CheckoutReq
  { customerName    :: Text
  , customerEmail   :: Text
  , customerPhone   :: Text
  , address         :: ShippingAddress
  , items           :: [CartItem]
  , paymentProvider :: Maybe Text  -- ^ "mercadopago" | "stripe"; Nothing = first enabled
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data CheckoutResp = CheckoutResp
  { orderRef  :: Text
  , initPoint :: Maybe Text  -- ^ hosted-checkout URL; Nothing when no provider is configured
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data OrderStatus
  = Created
  | PendingPayment
  | Paid
  | Shipped
  | Completed
  | Cancelled
  deriving (Show, Eq, Ord, Enum, Bounded, Generic, ToJSON, FromJSON)

orderStatusLabel :: OrderStatus -> Text
orderStatusLabel = \case
  Created        -> "Creado"
  PendingPayment -> "Pago pendiente"
  Paid           -> "Pagado"
  Shipped        -> "Enviado"
  Completed      -> "Completado"
  Cancelled      -> "Cancelado"

-- | The database representation ('created', 'pending_payment', …).
orderStatusToText :: OrderStatus -> Text
orderStatusToText = \case
  Created        -> "created"
  PendingPayment -> "pending_payment"
  Paid           -> "paid"
  Shipped        -> "shipped"
  Completed      -> "completed"
  Cancelled      -> "cancelled"

orderStatusFromText :: Text -> Maybe OrderStatus
orderStatusFromText t =
  lookup t [ (orderStatusToText s, s) | s <- [minBound .. maxBound] ]

data OrderSummary = OrderSummary
  { osId         :: Int64
  , osRef        :: Text
  , osStatus     :: OrderStatus
  , osCustomer   :: Text
  , osTotalCents :: Int
  , osWaybill    :: Maybe Text
  , osCreatedAt  :: UTCTime
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data OrderLine = OrderLine
  { olProductName    :: Text
  , olProductSku     :: Text
  , olQuantity       :: Int
  , olUnitPriceCents :: Int
  , olWeightGrams    :: Maybe Int
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

data OrderDetail = OrderDetail
  { odSummary   :: OrderSummary
  , odEmail     :: Text
  , odPhone     :: Text
  , odAddress   :: ShippingAddress
  , odLines     :: [OrderLine]
  , odMpStatus  :: Maybe Text
  , odMpPayment :: Maybe Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | Everything DHL asks for at the counter (or in MyDHL) for one order.
-- The sender block is 'store'.
data GuiaDhl = GuiaDhl
  { gReference          :: Text
  , gRecipientName      :: Text
  , gRecipientPhone     :: Text
  , gRecipientAddress   :: ShippingAddress
  , gItems              :: [OrderLine]
  , gTotalWeightGrams   :: Int
  , gDeclaredValueCents :: Int
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

newtype LoginRequest = LoginRequest
  { lrPassword :: Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

newtype ShipReq = ShipReq
  { srWaybill :: Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | The signed-in customer, as exposed to the frontend.
data UserInfo = UserInfo
  { uiName  :: Text
  , uiEmail :: Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | Which social-login providers the backend has credentials for.
newtype AuthConfig = AuthConfig
  { acProviders :: [Text]   -- ^ e.g. ["google"]
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | Which payment providers the backend has credentials for.
newtype PaymentConfig = PaymentConfig
  { pcProviders :: [Text]   -- ^ e.g. ["mercadopago", "stripe"]
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | A submission of the public Contacto form.
data ContactReq = ContactReq
  { crName    :: Text
  , crEmail   :: Text
  , crPhone   :: Text
  , crMessage :: Text
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | A stored contact message, as listed in the admin inbox.
data ContactMessage = ContactMessage
  { cmId        :: Int64
  , cmName      :: Text
  , cmEmail     :: Text
  , cmPhone     :: Text
  , cmMessage   :: Text
  , cmCreatedAt :: UTCTime
  , cmReadAt    :: Maybe UTCTime
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | One row of the admin Clientes view: a customer aggregated from their
-- orders (keyed by email; they may or may not have a Google account).
data CustomerSummary = CustomerSummary
  { csEmail           :: Text
  , csName            :: Text
  , csPhone           :: Text
  , csHasAccount      :: Bool
  , csOrderCount      :: Int
  , csTotalSpentCents :: Int
  , csLastOrderAt     :: UTCTime
  } deriving (Show, Eq, Generic, ToJSON, FromJSON)

-- | The physical store in Querétaro — the one place its identity lives.
-- The storefront renders it (header, contacto, footer) and the admin
-- prints it as the sender block of the DHL sheet.
data Store = Store
  { stName    :: Text
  , stAddress :: [Text]
  , stPhone   :: Text
  , stEmail   :: Text
  , stMapUrl  :: Text
  , stHours   :: [(Text, Text)]
  }

store :: Store
store = Store
  { stName    = "Directo — Refacciones para Electrodomésticos"
  , stAddress = ["Zaragoza Pte. 45, Centro", "Querétaro, Qro. 76000"]
  , stPhone   = "442 215 4990"
  , stEmail   = "crelsadecv@aol.com"
  , stMapUrl  = "https://www.google.com/maps?q=20.586015,-100.397845"
  , stHours   = [("Lun – Vie", "09:00 – 19:00"), ("Sábado", "09:00 – 14:00"), ("Domingo", "Cerrado")]
  }

-- | Render centavos as \"$1,234.50\".
centsToMxn :: Int -> Text
centsToMxn cents = "$" <> group (tshow pesos) <> "." <> T.justifyRight 2 '0' (tshow cts)
  where
    (pesos, cts) = cents `divMod` 100
    group = T.reverse . T.intercalate "," . T.chunksOf 3 . T.reverse

tshow :: Show a => a -> Text
tshow = T.pack . show

-- | Trimmed text, or 'Nothing' when blank.
nonEmpty :: Text -> Maybe Text
nonEmpty t = let s = T.strip t in if T.null s then Nothing else Just s
