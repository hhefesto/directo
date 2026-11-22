-- | Helpers shared by the client and admin frontends: JSON XHR wrappers,
-- browser-integration utilities (localStorage, location, print, clipboard)
-- and a few common widgets.
module Common
  ( postJsonXhr
  , putJsonXhr
  , postEmptyXhr
  , deleteXhr
  , getJson
  , decodeXhr
  , localStorageGet
  , localStorageSet
  , locationHash
  , setLocationHash
  , redirectTo
  , printPage
  , copyToClipboard
  , field
  , inputAttrs
  , statusBadge
  , fmtDay
  , fmtTime
  , mxn
  ) where

import           Data.Aeson                  (FromJSON, ToJSON, decodeStrict, encode)
import qualified Data.ByteString.Lazy        as BL
import           Data.Map.Strict             (Map)
import           Data.Text                   (Text)
import qualified Data.Text                   as T
import qualified Data.Text.Encoding          as TE
import           Data.Time                   (UTCTime, defaultTimeLocale, formatTime)
import qualified GHCJS.DOM                   as DOM
import qualified GHCJS.DOM.Location          as Location
import qualified GHCJS.DOM.Storage           as Storage
import           GHCJS.DOM.Types             (Location, Storage)
import qualified GHCJS.DOM.Window            as Window
import           Language.Javascript.JSaddle (JSM, MonadJSM, call, eval, jsg, liftJSM, toJSVal)
import           Reflex.Dom

import           Directo.Types

-- ── XHR ─────────────────────────────────────────────────────────────────

jsonReq :: ToJSON a => Text -> Text -> a -> XhrRequest Text
jsonReq method url body = XhrRequest method url $ def
  & xhrRequestConfig_headers  .~ ("Content-Type" =: "application/json")
  & xhrRequestConfig_sendData .~ TE.decodeUtf8 (BL.toStrict (encode body))

postJsonXhr, putJsonXhr :: ToJSON a => Text -> a -> XhrRequest Text
postJsonXhr = jsonReq "POST"
putJsonXhr  = jsonReq "PUT"

postEmptyXhr, deleteXhr, getJson :: Text -> XhrRequest ()
postEmptyXhr url = XhrRequest "POST" url def
deleteXhr url    = XhrRequest "DELETE" url def
getJson url      = XhrRequest "GET" url def

decodeXhr :: FromJSON a => XhrResponse -> Maybe a
decodeXhr r = case _xhrResponse_responseText r of
  Just t | _xhrResponse_status r == 200 -> decodeStrict (TE.encodeUtf8 t)
  _                                     -> Nothing

-- ── browser integration ─────────────────────────────────────────────────

withLocation :: MonadJSM m => (Location -> JSM a) -> m a
withLocation f = liftJSM (DOM.currentWindowUnchecked >>= Window.getLocation >>= f)

withStorage :: MonadJSM m => (Storage -> JSM a) -> m a
withStorage f = liftJSM (DOM.currentWindowUnchecked >>= Window.getLocalStorage >>= f)

localStorageGet :: MonadJSM m => Text -> m (Maybe Text)
localStorageGet key = withStorage (`Storage.getItem` key)

localStorageSet :: MonadJSM m => Text -> Text -> m ()
localStorageSet key val = withStorage (\s -> Storage.setItem s key val)

locationHash :: MonadJSM m => m Text
locationHash = withLocation Location.getHash

setLocationHash, redirectTo :: MonadJSM m => Text -> m ()
setLocationHash h = withLocation (`Location.setHash` h)
redirectTo url    = withLocation (`Location.setHref` url)

printPage :: MonadJSM m => m ()
printPage = liftJSM $ do
  _ <- eval ("window.print();" :: Text)
  pure ()

copyToClipboard :: MonadJSM m => Text -> m ()
copyToClipboard txt = liftJSM $ do
  f <- eval ("(function (t) { if (navigator.clipboard) { navigator.clipboard.writeText(t); } })" :: Text)
  this <- jsg ("window" :: Text)
  arg  <- toJSVal txt
  _ <- call f this [arg]
  pure ()

-- ── widgets ─────────────────────────────────────────────────────────────

-- | A labelled text input; @f@ tweaks the config (attributes, initial or set value).
field :: DomBuilder t m
      => Text
      -> (InputElementConfig EventResult t (DomBuilderSpace m) -> InputElementConfig EventResult t (DomBuilderSpace m))
      -> m (Dynamic t Text)
field label f = elClass "div" "field" $ do
  el "label" $ text label
  _inputElement_value <$> inputElement (f def)

-- | The initial-attributes lens of an input config, for 'field'.
inputAttrs :: Functor f
           => (Map AttributeName Text -> f (Map AttributeName Text))
           -> InputElementConfig er t s -> f (InputElementConfig er t s)
inputAttrs = inputElementConfig_elementConfig . elementConfig_initialAttributes

statusBadge :: DomBuilder t m => OrderStatus -> m ()
statusBadge s = elClass "span" ("badge " <> orderStatusToText s) $ text (orderStatusLabel s)

fmtDay, fmtTime :: UTCTime -> Text
fmtDay  = T.pack . formatTime defaultTimeLocale "%Y-%m-%d"
fmtTime = T.pack . formatTime defaultTimeLocale "%Y-%m-%d %H:%M"

mxn :: Int -> Text
mxn cents = centsToMxn cents <> " MXN"
