-- | Minimal Stripe Checkout (hosted page) client.
--
-- Stripe is the wallet provider: Apple Pay and Google Pay surface
-- automatically on Stripe's hosted checkout page for eligible
-- devices/browsers once enabled in the Stripe Dashboard — no extra
-- integration or Apple domain verification needed on our side.
--
-- Configured through the environment:
--   STRIPE_SECRET_KEY     — enables Stripe when present
--   STRIPE_WEBHOOK_SECRET — enables Stripe-Signature verification
module Stripe
  ( StripeConfig(..)
  , loadConfig
  , enabled
  , createCheckoutSession
  , fetchSessionStatus
  , verifySignature
  ) where

import           Data.Aeson         (Value, decode)
import qualified Data.ByteString    as BS
import           Data.Maybe         (fromMaybe, isJust)
import           Data.Text          (Text)
import qualified Data.Text          as T
import qualified Data.Text.Encoding as TE
import           Network.HTTP.Client
import           System.Environment (lookupEnv)

import           Directo.Types
import           Util

data StripeConfig = StripeConfig
  { stSecretKey     :: Maybe Text
  , stWebhookSecret :: Maybe Text
  , stBaseUrl       :: Text      -- ^ public base URL for success_url / cancel_url
  , stManager       :: Manager
  }

loadConfig :: Text -> Manager -> IO StripeConfig
loadConfig baseUrl manager = do
  key    <- fmap T.pack <$> lookupEnv "STRIPE_SECRET_KEY"
  secret <- fmap T.pack <$> lookupEnv "STRIPE_WEBHOOK_SECRET"
  pure (StripeConfig key secret baseUrl manager)

enabled :: StripeConfig -> Bool
enabled = isJust . stSecretKey

-- | Stripe's API is form-encoded; no params means GET. Nothing when disabled.
call :: StripeConfig -> String -> [(BS.ByteString, BS.ByteString)] -> IO (Maybe Value)
call cfg url params = case stSecretKey cfg of
  Nothing  -> pure Nothing
  Just key -> do
    req0 <- parseRequest url
    let reqForm = if null params then req0 else urlEncodedBody params req0
        req = reqForm { requestHeaders = ("Authorization", "Bearer " <> TE.encodeUtf8 key) : requestHeaders reqForm }
    decode . responseBody <$> httpLbs req (stManager cfg)

-- | Create a hosted Checkout Session; returns (sessionId, url). Amounts
-- are MXN centavos, which is exactly our unit.
createCheckoutSession :: StripeConfig -> Text -> [OrderLine] -> IO (Maybe (Text, Text))
createCheckoutSession cfg ref orderLines = do
  let base = stBaseUrl cfg
      params =
        [ ("mode", "payment")
        , ("client_reference_id", TE.encodeUtf8 ref)
        , ("success_url", TE.encodeUtf8 (base <> "/#/pago/exito?ref=" <> ref))
        , ("cancel_url",  TE.encodeUtf8 (base <> "/#/pago/error?ref=" <> ref))
        ] ++ concat
        [ [ (li "price_data][currency",           "mxn")
          , (li "price_data][product_data][name", TE.encodeUtf8 (olProductName l))
          , (li "price_data][unit_amount",        TE.encodeUtf8 (tshow (olUnitPriceCents l)))
          , (li "quantity",                       TE.encodeUtf8 (tshow (olQuantity l)))
          ]
        | (i, l) <- zip [0 :: Int ..] orderLines
        , let li f = "line_items[" <> TE.encodeUtf8 (tshow i) <> "][" <> f <> "]"
        ]
  resp <- call cfg "https://api.stripe.com/v1/checkout/sessions" params
  pure $ resp >>= \o -> (,) <$> strField "id" o <*> strField "url" o

-- | A Checkout Session's payment_status ("paid" | "unpaid" |
-- "no_payment_required") — the polling fallback when the webhook can't reach us.
fetchSessionStatus :: StripeConfig -> Text -> IO (Maybe Text)
fetchSessionStatus cfg sessionId = (>>= strField "payment_status")
  <$> call cfg ("https://api.stripe.com/v1/checkout/sessions/" <> T.unpack sessionId) []

-- | Verify Stripe's Stripe-Signature header over the raw request body:
--   Stripe-Signature: t=<ts>,v1=<hmac-sha256-hex>[,v1=…]
--   signed payload:   "<ts>.<raw body>"
-- When no secret is configured, everything verifies (the session-API
-- lookup remains the source of truth).
verifySignature :: StripeConfig -> Maybe Text -> BS.ByteString -> Bool
verifySignature cfg mSignature rawBody =
  case stWebhookSecret cfg of
    Nothing     -> True
    Just secret -> fromMaybe False $ do
      parts <- kvPairs "," <$> mSignature
      ts <- lookup "t" parts
      let digest = hmacHex secret (TE.encodeUtf8 ts <> "." <> rawBody)
      pure (any (constantTimeEq digest . TE.encodeUtf8 . T.toLower) [ v | ("v1", v) <- parts ])
