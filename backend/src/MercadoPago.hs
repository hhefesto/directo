-- | Minimal Mercado Pago Checkout Pro client.
--
-- Configured through the environment:
--   MERCADOPAGO_ACCESS_TOKEN   — enables MP when present
--   MERCADOPAGO_WEBHOOK_SECRET — enables x-signature verification when present
module MercadoPago
  ( MpConfig(..)
  , loadConfig
  , enabled
  , createPreference
  , fetchPaymentStatus
  , searchPaymentByRef
  , verifySignature
  ) where

import           Data.Aeson         (Value (..), decode, encode, object, (.=))
import           Data.Foldable      (toList)
import           Data.Maybe         (fromMaybe, isJust, listToMaybe)
import           Data.Text          (Text)
import qualified Data.Text          as T
import qualified Data.Text.Encoding as TE
import           Network.HTTP.Client
import           System.Environment (lookupEnv)

import           Directo.Types
import           Util

data MpConfig = MpConfig
  { mpAccessToken   :: Maybe Text
  , mpWebhookSecret :: Maybe Text
  , mpBaseUrl       :: Text      -- ^ public base URL for back_urls / notification_url
  , mpManager       :: Manager
  }

loadConfig :: Text -> Manager -> IO MpConfig
loadConfig baseUrl manager = do
  token  <- fmap T.pack <$> lookupEnv "MERCADOPAGO_ACCESS_TOKEN"
  secret <- fmap T.pack <$> lookupEnv "MERCADOPAGO_WEBHOOK_SECRET"
  pure (MpConfig token secret baseUrl manager)

enabled :: MpConfig -> Bool
enabled = isJust . mpAccessToken

-- | GET (no body) or POST (JSON body) with the access token; Nothing when disabled.
call :: MpConfig -> String -> Maybe Value -> IO (Maybe Value)
call cfg url mBody = case mpAccessToken cfg of
  Nothing    -> pure Nothing
  Just token -> do
    req0 <- parseRequest url
    let req = req0
          { method         = maybe "GET" (const "POST") mBody
          , requestHeaders = [ ("Authorization", "Bearer " <> TE.encodeUtf8 token)
                             , ("Content-Type", "application/json") ]
          , requestBody    = maybe mempty (RequestBodyLBS . encode) mBody
          }
    decode . responseBody <$> httpLbs req (mpManager cfg)

-- | Create a Checkout Pro preference; returns (preferenceId, initPoint).
createPreference :: MpConfig -> Text -> [OrderLine] -> IO (Maybe (Text, Text))
createPreference cfg ref orderLines = do
  let backUrl st = mpBaseUrl cfg <> "/#/pago/" <> st <> "?ref=" <> ref
      body = object
        [ "items" .=
            [ object [ "title"       .= olProductName l
                     , "quantity"    .= olQuantity l
                     , "unit_price"  .= (fromIntegral (olUnitPriceCents l) / 100 :: Double)
                     , "currency_id" .= ("MXN" :: Text) ]
            | l <- orderLines ]
        , "external_reference" .= ref
        , "back_urls" .= object
            [ "success" .= backUrl "exito", "failure" .= backUrl "error", "pending" .= backUrl "pendiente" ]
        , "auto_return"      .= ("approved" :: Text)
        , "notification_url" .= (mpBaseUrl cfg <> "/api/webhooks/mercadopago")
        ]
  resp <- call cfg "https://api.mercadopago.com/checkout/preferences" (Just body)
  pure $ resp >>= \o -> (,) <$> strField "id" o <*> strField "init_point" o

-- | Look up one payment by its id; returns (externalReference, status).
fetchPaymentStatus :: MpConfig -> Text -> IO (Maybe (Text, Text))
fetchPaymentStatus cfg paymentId = do
  resp <- call cfg ("https://api.mercadopago.com/v1/payments/" <> T.unpack paymentId) Nothing
  pure $ resp >>= \o -> (,) <$> strField "external_reference" o <*> strField "status" o

-- | The most recent payment attached to an order reference; returns (paymentId, status).
searchPaymentByRef :: MpConfig -> Text -> IO (Maybe (Text, Text))
searchPaymentByRef cfg ref = do
  resp <- call cfg
    ("https://api.mercadopago.com/v1/payments/search?sort=date_created&criteria=desc&external_reference=" <> T.unpack ref)
    Nothing
  pure $ do
    Array results <- field "results" =<< resp
    first <- listToMaybe (toList results)
    (,) <$> idField "id" first <*> strField "status" first

-- | Verify Mercado Pago's x-signature header:
--   x-signature: ts=<ts>,v1=<hmac-sha256-hex>
--   manifest:    "id:<data.id>;request-id:<x-request-id>;ts:<ts>;"
-- Verification is defense-in-depth; the payments-API lookup remains the
-- source of truth. When no secret is configured, everything verifies.
verifySignature :: MpConfig -> Maybe Text -> Maybe Text -> Text -> Bool
verifySignature cfg mSignature mRequestId dataId =
  case mpWebhookSecret cfg of
    Nothing     -> True
    Just secret -> fromMaybe False $ do
      parts <- kvPairs "," <$> mSignature
      ts <- lookup "ts" parts
      v1 <- lookup "v1" parts
      let manifest = "id:" <> T.toLower dataId <> ";"
                   <> maybe "" (\rid -> "request-id:" <> rid <> ";") mRequestId
                   <> "ts:" <> ts <> ";"
      pure (constantTimeEq (hmacHex secret (TE.encodeUtf8 manifest)) (TE.encodeUtf8 (T.toLower v1)))
