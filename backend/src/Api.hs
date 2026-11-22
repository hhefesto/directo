-- | The HTTP API: storefront and customer session, then the admin panel
-- behind a single cookie check.
module Api
  ( API
  , AppEnv(..)
  , app
  ) where

import           Control.Concurrent.MVar    (MVar, withMVar)
import           Control.Exception          (try)
import           Control.Monad              (join, unless, void, when)
import           Control.Monad.IO.Class     (liftIO)
import           Data.Aeson                 (Value, decodeStrict)
import           Data.ByteString            (ByteString)
import           Data.Foldable              (for_)
import           Data.Int                   (Int64)
import           Data.Maybe                 (fromMaybe, isNothing, listToMaybe)
import           Data.Text                  (Text)
import           Data.Traversable           (for)
import           Database.PostgreSQL.Simple (Connection)
import           Servant

import           Directo.Types
import qualified Auth
import qualified Db
import qualified MercadoPago                as MP
import qualified OAuth
import qualified Stripe
import           Util                       (field, idField, strField)

data AppEnv = AppEnv
  { envConn         :: MVar Connection
  , envMp           :: MP.MpConfig
  , envStripe       :: Stripe.StripeConfig
  , envOAuth        :: OAuth.OAuthEnv
  , envAdminHash    :: ByteString
  , envCookieSecure :: Bool
  }

type CookieHeader = Header "Cookie" Text
type SetCookie a  = Headers '[Header "Set-Cookie" Text] a
type Redirect     = Verb 'GET 302 '[JSON] (Headers '[Header "Location" Text] NoContent)
type RedirectWithCookie = Verb 'GET 302 '[JSON]
                      (Headers '[Header "Location" Text, Header "Set-Cookie" Text] NoContent)

type API = "api" :> (StoreAPI :<|> "admin" :> AdminAPI)

type StoreAPI
  =    "products"       :> Get '[JSON] [Product]
  :<|> "orders"         :> CookieHeader :> ReqBody '[JSON] CheckoutReq :> Post '[JSON] CheckoutResp
  :<|> "orders"         :> Capture "ref" Text :> "status" :> Get '[JSON] OrderStatus
  :<|> "payment-config" :> Get '[JSON] PaymentConfig
  :<|> "contact"        :> ReqBody '[JSON] ContactReq :> Post '[JSON] NoContent
  -- social login (provider-generic; /api/auth/config lists what's enabled)
  :<|> "auth" :> "config" :> Get '[JSON] AuthConfig
  :<|> "auth" :> Capture "provider" Text :> "login" :> Redirect
  :<|> "auth" :> Capture "provider" Text :> "callback"
         :> QueryParam "code" Text :> QueryParam "state" Text :> RedirectWithCookie
  :<|> "me"        :> CookieHeader :> Get '[JSON] UserInfo
  :<|> "logout"    :> CookieHeader :> Post '[JSON] (SetCookie NoContent)
  :<|> "my-orders" :> CookieHeader :> Get '[JSON] [OrderSummary]
  :<|> "webhooks" :> "stripe" :> Header "Stripe-Signature" Text
         :> ReqBody '[OctetStream] ByteString :> Post '[JSON] NoContent
  :<|> "webhooks" :> "mercadopago" :> Header "x-signature" Text :> Header "x-request-id" Text
         :> ReqBody '[JSON] Value :> Post '[JSON] NoContent

type AdminAPI
  =    "login"  :> ReqBody '[JSON] LoginRequest :> Post '[JSON] (SetCookie NoContent)
  :<|> "logout" :> CookieHeader :> Post '[JSON] (SetCookie NoContent)
  :<|> CookieHeader :> ProtectedAPI

-- | Everything behind the admin session (checked once, in 'protected').
type ProtectedAPI
  =    "me"        :> Get '[JSON] NoContent
  :<|> "products"  :> Get '[JSON] [Product]
  :<|> "products"  :> ReqBody '[JSON] ProductInput :> Post '[JSON] Product
  :<|> "products"  :> Capture "id" Int64 :> ReqBody '[JSON] ProductInput :> Put '[JSON] Product
  :<|> "products"  :> Capture "id" Int64 :> Delete '[JSON] NoContent
  :<|> "orders"    :> QueryParam "status" Text :> Get '[JSON] [OrderSummary]
  :<|> "orders"    :> Capture "id" Int64 :> Get '[JSON] OrderDetail
  :<|> "orders"    :> Capture "id" Int64 :> "guia"      :> Get '[JSON] GuiaDhl
  :<|> "orders"    :> Capture "id" Int64 :> "mark-paid" :> Post '[JSON] NoContent
  :<|> "orders"    :> Capture "id" Int64 :> "ship"      :> ReqBody '[JSON] ShipReq :> Post '[JSON] NoContent
  :<|> "orders"    :> Capture "id" Int64 :> "complete"  :> Post '[JSON] NoContent
  :<|> "orders"    :> Capture "id" Int64 :> "cancel"    :> Post '[JSON] NoContent
  :<|> "customers" :> Get '[JSON] [CustomerSummary]
  :<|> "customers" :> Capture "email" Text :> "orders" :> Get '[JSON] [OrderSummary]
  :<|> "messages"  :> Get '[JSON] [ContactMessage]
  :<|> "messages"  :> Capture "id" Int64 :> "read" :> Post '[JSON] NoContent

app :: AppEnv -> Application
app env = serve (Proxy :: Proxy API) (storeServer env :<|> adminServer env)

withDb :: AppEnv -> (Connection -> IO a) -> Handler a
withDb env f = liftIO (withMVar (envConn env) f)

enabledProviders :: AppEnv -> [Text]
enabledProviders env =
  [ "mercadopago" | MP.enabled (envMp env) ] ++ [ "stripe" | Stripe.enabled (envStripe env) ]

currentUser :: AppEnv -> Maybe Text -> Handler (Maybe (Int64, UserInfo))
currentUser env mCookie = case mCookie >>= Auth.cookieToken Auth.userCookie of
  Nothing    -> pure Nothing
  Just token -> withDb env (`Db.userForSession` token)

-- | Map a Mercado Pago payment status onto the order state machine.
applyPaymentStatus :: AppEnv -> Int64 -> Text -> Text -> Handler ()
applyPaymentStatus env oid paymentId mpStatus = void . withDb env $ \c -> do
  Db.recordPayment c oid paymentId mpStatus
  case mpStatus of
    "approved" -> Db.transition c oid Paid (Just ("pago MP " <> paymentId))
    s | s `elem` ["rejected", "cancelled", "refunded", "charged_back"] ->
      Db.transition c oid Cancelled (Just ("pago MP " <> s))
    _ -> pure False

-- ── storefront ──────────────────────────────────────────────────────────

storeServer :: AppEnv -> Server StoreAPI
storeServer env =
       withDb env Db.listProducts
  :<|> checkoutH
  :<|> orderStatusH
  :<|> pure (PaymentConfig (enabledProviders env))
  :<|> contactH
  :<|> pure (AuthConfig (OAuth.providerNames (envOAuth env)))
  :<|> authLoginH
  :<|> authCallbackH
  :<|> (\mCookie -> currentUser env mCookie >>= maybe (throwError err401) (pure . snd))
  :<|> userLogoutH
  :<|> (\mCookie -> currentUser env mCookie
          >>= maybe (throwError err401) (\(uid, _) -> withDb env (`Db.listOrdersForUser` uid)))
  :<|> stripeWebhookH
  :<|> mpWebhookH
  where
    checkoutH mCookie req = do
      created <- withDb env $ \c -> try (Db.createOrder c req)
      (oid, ref, orderLines) <- either (throwError . orderError) pure created
      mUser <- currentUser env mCookie
      for_ mUser $ \(uid, _) -> withDb env $ \c -> Db.attachOrderUser c oid uid
      -- the requested provider if it's enabled, else the first one that is
      let provider = case paymentProvider req of
            Just p | p `elem` enabledProviders env -> Just p
            _ -> listToMaybe (enabledProviders env)
          session = case provider of
            Just "stripe"      -> Just (Stripe.createCheckoutSession (envStripe env), Db.setStripeSession)
            Just "mercadopago" -> Just (MP.createPreference (envMp env), Db.setPreference)
            _                  -> Nothing
      url <- fmap join . for session $ \(create, record) -> do
        m <- liftIO (create ref orderLines)
        for m $ \(sid, u) -> u <$ withDb env (\c -> do
          record c oid sid
          Db.transition c oid PendingPayment (Just ("sesión de pago " <> sid)))
      pure (CheckoutResp ref url)

    orderError = \case
      Db.EmptyCart        -> err400 { errBody = "carrito vacío" }
      Db.UnknownProduct _ -> err400 { errBody = "producto desconocido" }
      Db.OutOfStock _     -> err409 { errBody = "sin existencias" }

    orderStatusH ref = do
      (oid, st, provider, sid) <- withDb env (`Db.orderByRef` ref) >>= maybe (throwError err404) pure
      if st /= PendingPayment then pure st else do
        -- poll the provider (rate-limited) so the flow works even without a reachable webhook
        due <- withDb env $ \c -> Db.pollDue c oid 30
        when due $ case (provider, sid) of
          (Just "stripe", Just s) -> do
            paid <- liftIO (Stripe.fetchSessionStatus (envStripe env) s)
            when (paid == Just "paid") . void . withDb env $ \c ->
              Db.transition c oid Paid (Just ("pago Stripe " <> s))
          _ -> do
            mPayment <- liftIO (MP.searchPaymentByRef (envMp env) ref)
            for_ mPayment $ \(pid, mpStatus) -> applyPaymentStatus env oid pid mpStatus
        maybe st (\(_, st', _, _) -> st') <$> withDb env (`Db.orderByRef` ref)

    contactH cr = do
      when (any (isNothing . nonEmpty) [crName cr, crEmail cr, crMessage cr]) $
        throwError err400 { errBody = "nombre, email y mensaje son obligatorios" }
      NoContent <$ withDb env (`Db.insertContactMessage` cr)

    authLoginH providerName = case OAuth.lookupProvider (envOAuth env) providerName of
      Nothing -> throwError err404 { errBody = "proveedor no habilitado" }
      Just p  -> (`addHeader` NoContent) <$> liftIO (OAuth.authorizeUrl (envOAuth env) p)

    authCallbackH providerName mCode mState = do
      let failRedirect = pure (addHeader "/#/cuenta?login=error" (addHeader "" NoContent))
      case (OAuth.lookupProvider (envOAuth env) providerName, mCode, mState) of
        (Just p, Just code, Just st) -> do
          okState <- liftIO (OAuth.consumeState (envOAuth env) st)
          mClaims <- if okState then liftIO (OAuth.exchangeCode (envOAuth env) p code) else pure Nothing
          case mClaims of
            Nothing -> failRedirect
            Just claims -> do
              token <- liftIO Auth.generateToken
              withDb env $ \c -> do
                uid <- Db.upsertUser c providerName (OAuth.cSubject claims) (OAuth.cEmail claims) (OAuth.cName claims)
                Db.insertUserSession c token uid
              pure $ addHeader "/#/cuenta?login=ok"
                (addHeader (Auth.setCookie Auth.userCookie (envCookieSecure env) token) NoContent)
        _ -> failRedirect

    userLogoutH mCookie = do
      for_ (mCookie >>= Auth.cookieToken Auth.userCookie) $ \t -> withDb env (`Db.deleteUserSession` t)
      pure (addHeader (Auth.clearCookie Auth.userCookie (envCookieSecure env)) NoContent)

    -- Stripe signs the raw body, so this route takes bytes and decodes JSON
    -- only after verification. Always 200: Stripe retries on anything else.
    stripeWebhookH mSig rawBody = do
      when (Stripe.verifySignature (envStripe env) mSig rawBody) $
        for_ (decodeStrict rawBody) $ \ev -> do
          let obj    = field "data" ev >>= field "object"
              evType = fromMaybe "" (strField "type" ev)
          for_ (obj >>= strField "id") $ \sid -> do
            mOid <- withDb env (`Db.orderIdByStripeSession` sid)
            for_ mOid $ \oid ->
              if evType `elem` ["checkout.session.completed", "checkout.session.async_payment_succeeded"]
                   && (obj >>= strField "payment_status") == Just "paid"
                then void . withDb env $ \c -> Db.transition c oid Paid (Just ("pago Stripe " <> sid))
                else when (evType `elem` ["checkout.session.async_payment_failed", "checkout.session.expired"]) $
                  void . withDb env $ \c -> Db.transition c oid Cancelled (Just ("Stripe " <> evType))
      pure NoContent

    -- Always 200: Mercado Pago retries on anything else.
    mpWebhookH mSig mReqId payload = do
      let isPayment = any (\k -> strField k payload == Just "payment") ["type", "topic"]
      for_ (field "data" payload >>= idField "id") $ \dataId ->
        when (isPayment && MP.verifySignature (envMp env) mSig mReqId dataId) $ do
          mPayment <- liftIO (MP.fetchPaymentStatus (envMp env) dataId)
          for_ mPayment $ \(extRef, mpStatus) -> do
            mOrder <- withDb env (`Db.orderByRef` extRef)
            for_ mOrder $ \(oid, _, _, _) -> applyPaymentStatus env oid dataId mpStatus
      pure NoContent

-- ── admin ───────────────────────────────────────────────────────────────

adminServer :: AppEnv -> Server AdminAPI
adminServer env = loginH :<|> logoutH :<|> protected env
  where
    loginH (LoginRequest password)
      | Auth.verifyPassword (envAdminHash env) password = do
          token <- liftIO Auth.generateToken
          withDb env (`Db.insertSession` token)
          pure (addHeader (Auth.setCookie Auth.adminCookie (envCookieSecure env) token) NoContent)
      | otherwise = throwError err401 { errBody = "contraseña incorrecta" }

    logoutH mCookie = do
      for_ (mCookie >>= Auth.cookieToken Auth.adminCookie) $ \t -> withDb env (`Db.deleteSession` t)
      pure (addHeader (Auth.clearCookie Auth.adminCookie (envCookieSecure env)) NoContent)

-- | The admin routes, with the session check applied once to all of them.
protected :: AppEnv -> Maybe Text -> Server ProtectedAPI
protected env mCookie = hoistServer (Proxy :: Proxy ProtectedAPI) (requireAdmin >>) $
       pure NoContent
  :<|> withDb env Db.listAllProducts
  :<|> (\input -> withDb env (`Db.insertProduct` input))
  :<|> (\pid input -> withDb env (\c -> Db.updateProduct c pid input) >>= orNotFound)
  :<|> (\pid -> NoContent <$ withDb env (`Db.deactivateProduct` pid))
  :<|> (\mStatus -> withDb env (`Db.listOrders` (mStatus >>= orderStatusFromText)))
  :<|> (\oid -> withDb env (`Db.getOrderDetail` oid) >>= orNotFound)
  :<|> (\oid -> withDb env (`Db.guiaFor` oid) >>= orNotFound)
  :<|> (\oid -> transitionH oid Paid (Just "pago confirmado manualmente"))
  :<|> shipH
  :<|> (\oid -> transitionH oid Completed Nothing)
  :<|> (\oid -> transitionH oid Cancelled (Just "cancelado por administrador"))
  :<|> withDb env Db.listCustomers
  :<|> (\email -> withDb env (`Db.listOrdersForEmail` email))
  :<|> withDb env Db.listContactMessages
  :<|> (\mid -> NoContent <$ withDb env (`Db.markMessageRead` mid))
  where
    requireAdmin = case mCookie >>= Auth.cookieToken Auth.adminCookie of
      Nothing    -> throwError err401
      Just token -> withDb env (`Db.sessionExists` token) >>= (`unless` throwError err401)

    orNotFound = maybe (throwError err404) pure

    transitionH oid to note = ensure =<< withDb env (\c -> Db.transition c oid to note)

    shipH oid (ShipReq waybill) = ensure =<< withDb env (\c -> do
      moved <- Db.transition c oid Shipped (Just ("guía DHL: " <> waybill))
      moved <$ when moved (Db.setWaybill c oid waybill))

    ensure ok = NoContent <$ unless ok (throwError err409 { errBody = "transición inválida" })
