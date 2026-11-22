-- | Admin password check and the two session cookies.
module Auth
  ( getPasswordHash
  , verifyPassword
  , generateToken
  , Cookie
  , adminCookie
  , userCookie
  , setCookie
  , clearCookie
  , cookieToken
  ) where

import           Crypto.BCrypt         (validatePassword)
import           Data.ByteString       (ByteString)
import qualified Data.ByteString.Char8 as BC8
import           Data.Text             (Text)
import qualified Data.Text             as T
import           Data.UUID             (toText)
import           Data.UUID.V4          (nextRandom)
import           System.Environment    (lookupEnv)
import           System.IO             (hPutStrLn, stderr)

import           Directo.Types         (tshow)
import           Util                  (kvPairs)

getPasswordHash :: IO ByteString
getPasswordHash = do
  mFile <- lookupEnv "DIRECTO_ADMIN_PASSWORD_HASH_FILE"
  mEnv  <- lookupEnv "DIRECTO_ADMIN_PASSWORD_HASH"
  case (mFile, mEnv) of
    (Just path, _) -> BC8.pack <$> readFile path
    (_, Just hash) | not (null hash) -> pure (BC8.pack hash)
    _ -> do
      hPutStrLn stderr "DIRECTO_ADMIN_PASSWORD_HASH is not set; using development admin password \"directo\"."
      pure devPasswordHash

-- bcrypt of "directo" — development only; production loads the agenix hash.
devPasswordHash :: ByteString
devPasswordHash =
  "$2y$12$8Fw/.JkkuhQNEN7xrWb2nuPfI2cher80HNMRmfpiYNasbFQppl1aK"

verifyPassword :: ByteString -> Text -> Bool
verifyPassword hash password =
  validatePassword (BC8.takeWhile (/= '\n') hash) (BC8.pack (T.unpack password))

generateToken :: IO Text
generateToken = toText <$> nextRandom

data Cookie = Cookie
  { cName     :: Text
  , cSameSite :: Text
  , cMaxAge   :: Int
  }

adminCookie, userCookie :: Cookie
adminCookie = Cookie "directo_admin" "Strict" 86400
-- Lax (not Strict) so it survives the top-level redirect back from the OAuth provider.
userCookie  = Cookie "directo_user"  "Lax"    2592000

-- | A Set-Cookie header value.
setCookie :: Cookie -> Bool -> Text -> Text
setCookie c secure token = T.intercalate "; " $
  [ cName c <> "=" <> token, "Path=/", "HttpOnly"
  , "SameSite=" <> cSameSite c, "Max-Age=" <> tshow (cMaxAge c) ]
  <> [ "Secure" | secure ]

clearCookie :: Cookie -> Bool -> Text
clearCookie c secure = setCookie c { cMaxAge = 0 } secure "deleted"

-- | The session token carried by a Cookie request header.
cookieToken :: Cookie -> Text -> Maybe Text
cookieToken c = lookup (cName c) . kvPairs ";"
