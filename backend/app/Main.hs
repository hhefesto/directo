module Main where

import           Control.Concurrent.MVar  (newMVar)
import qualified Data.Text                as T
import           Network.HTTP.Client.TLS  (newTlsManager)
import qualified Network.Wai.Handler.Warp as Warp
import           System.Environment       (lookupEnv)
import           System.IO                (BufferMode (..), hSetBuffering, stdout)

import qualified Api
import qualified Auth
import qualified Db
import qualified MercadoPago              as MP
import qualified OAuth
import qualified Stripe

main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  port    <- maybe 3002 read <$> lookupEnv "DIRECTO_PORT"
  baseUrl <- maybe "http://localhost" T.pack <$> lookupEnv "DIRECTO_PUBLIC_BASE_URL"
  manager <- newTlsManager
  env <- Api.AppEnv
    <$> (newMVar =<< Db.initDb)
    <*> MP.loadConfig baseUrl manager
    <*> Stripe.loadConfig baseUrl manager
    <*> OAuth.loadOAuthEnv baseUrl manager
    <*> Auth.getPasswordHash
    <*> ((== Just "1") <$> lookupEnv "DIRECTO_COOKIE_SECURE")
  putStrLn ("directo-backend listening on port " <> show port)
  Warp.run port (Api.app env)
