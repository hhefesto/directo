-- | Small helpers shared by the backend modules: loose JSON field access
-- (provider responses are read field-by-field), @k=v@ header parsing and
-- the HMAC pieces both webhook verifiers use.
module Util
  ( field
  , strField
  , idField
  , kvPairs
  , hmacHex
  , constantTimeEq
  ) where

import qualified Crypto.Hash.SHA256     as SHA256
import           Data.Aeson             (Value (..))
import           Data.Aeson.Key         (Key)
import qualified Data.Aeson.KeyMap      as KM
import qualified Data.ByteString        as BS
import qualified Data.ByteString.Base16 as B16
import           Data.Text              (Text)
import qualified Data.Text              as T
import qualified Data.Text.Encoding     as TE

import           Directo.Types          (tshow)

-- | Descend into an object's field.
field :: Key -> Value -> Maybe Value
field k (Object o) = KM.lookup k o
field _ _          = Nothing

-- | A string-valued field.
strField :: Key -> Value -> Maybe Text
strField k v = case field k v of
  Just (String s) -> Just s
  _               -> Nothing

-- | An id field, which Mercado Pago sends as a number or a string.
idField :: Key -> Value -> Maybe Text
idField k v = case field k v of
  Just (String s) -> Just s
  Just (Number n) -> Just (tshow (truncate n :: Integer))
  _               -> Nothing

-- | Parse @k=v<sep>k2=v2@ (cookies use @;@, signature headers @,@).
kvPairs :: Text -> Text -> [(Text, Text)]
kvPairs sep = map (fmap (T.drop 1) . T.breakOn "=" . T.strip) . T.splitOn sep

-- | Lower-case hex HMAC-SHA256, as both providers sign their webhooks.
hmacHex :: Text -> BS.ByteString -> BS.ByteString
hmacHex secret = B16.encode . SHA256.hmac (TE.encodeUtf8 secret)

-- | Equality that doesn't leak where two digests diverge.
constantTimeEq :: BS.ByteString -> BS.ByteString -> Bool
constantTimeEq a b =
  BS.length a == BS.length b
    && 0 == foldr (\(x, y) acc -> acc + fromEnum (x /= y)) 0 (BS.zip a b)
