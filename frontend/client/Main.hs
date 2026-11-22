-- | directo — customer storefront SPA.
--
-- An improved redesign of the legacy directo-qro.com: same pages, copy
-- and catalog, rebuilt on the "ficha de almacén" design system
-- (static/site/base.css). Views stay mounted and are shown/hidden by CSS
-- so events wire statically; the cart mirrors to localStorage to survive
-- the hosted-checkout redirect round-trip. Deep links ride the location
-- hash (#/tienda, #/producto/<slug>, #/pago/exito?ref=…), read once at
-- startup and written on every navigation.
module Main where

import           Control.Monad        (forM_, join, when)
import           Data.Aeson           (decodeStrict, encode)
import qualified Data.ByteString.Lazy as BL
import           Data.Char            (isDigit)
import           Data.Int             (Int64)
import           Data.List            (find, intersperse)
import           Data.Map.Strict      (Map)
import qualified Data.Map.Strict      as M
import           Data.Maybe           (fromMaybe, isJust)
import           Data.Text            (Text)
import qualified Data.Text            as T
import qualified Data.Text.Encoding   as TE
import           Reflex.Dom

import           Common
import           Directo.Types

main :: IO ()
main = mainWidget bodyW

-- ── views ───────────────────────────────────────────────────────────────

data View
  = VInicio
  | VInfo Text        -- ^ one of the seven category info pages, by slug
  | VTienda (Maybe Category)
  | VProducto Text    -- ^ product slug
  | VContacto
  | VCarrito
  | VCheckout
  | VConfirmacion
  | VCuenta
  | VPago Text Text   -- ^ kind (exito|error|pendiente), order ref
  deriving (Eq, Show)

-- | The seven informational pages, copy from the legacy site.
data InfoPage = InfoPage
  { ipSlug  :: Text
  , ipNav   :: Text
  , ipTitle :: Text
  , ipParas :: [Text]
  , ipCat   :: Category
  }

infoPages :: [InfoPage]
infoPages =
  [ InfoPage "lavadoras" "Lavadoras"
      "Asegura tu compostura con refacciones para lavadoras originales"
      [ "En Directo contamos con un amplio surtido de refacciones para lavadoras, por lo que con nosotros encontrarás desde agitadores, bandas, bombas, flechas, transmisiones y poleas hasta válvulas de todas las marcas."
      , "Ya sean modelos recientes o antiguos, contamos con cualquier refacción para lavadoras, incluidas tarjetas electrónicas de todas las marcas."
      ]
      Lavadoras
  , InfoPage "secadoras" "Secadoras"
      "Óptimos resultados con nuestras refacciones para secadoras"
      [ "Si de refacciones para secadoras se trata, en Directo encontrarás cualquier tipo de banda para secadora, ignitores, espreas, motores, fieltros, deslizadores, ductos y trampas de pelusa para el cuidado de las prendas."
      , "Sea cual sea la marca de tu secadora, contamos con todas las tarjetas electrónicas, sensores y termostatos que tu equipo necesita."
      ]
      Secadoras
  , InfoPage "refrigeradores-domesticos" "Refrigeradores Domésticos"
      "Mejora su vida útil con refacciones para refrigeración de calidad"
      [ "¿Necesitas refacciones para refrigeración? Las puedes encontrar en Directo: tenemos desde tarjetas electrónicas, focos, apagadores, controles y gases refrigerantes hasta tubería de cobre, soldadura, tanques y boquillas para soldar, manifolds, motores condensadores, aspas de aluminio y plástico, válvulas de expansión, gas R-600, gas R-290, aceites y deshidratadores."
      ]
      Refrigeradores
  , InfoPage "aire-acondicionado" "Aire Acondicionado"
      "¡Refacciones para aire acondicionado originales!"
      [ "Para tu comodidad, en Directo contamos con minisplits marca Whirlpool en voltajes de 110 y 220, tanto de solo frío como de frío/calor, además de sus refacciones."
      ]
      AiresAcondicionados
  , InfoPage "extractores-de-aire" "Extractores de Aire"
      "Tenemos todo tipo de refacciones para extractores de aire"
      [ "Si de extractores de aire y sus refacciones se trata, en Directo tenemos los equipos y sus piezas originales: extractores centrífugos de 4 a 10 pulgadas, extractores axiales de 20 a 50 cm de diámetro, baleros, capacitores de arranque y trabajo, aspas y turbinas."
      ]
      Extractores
  , InfoPage "licuadoras-y-enseres-menores" "Licuadoras y Enseres Menores"
      "Conoce las refacciones para electrodomésticos originales y genéricas"
      [ "Somos especialistas en refacciones para electrodomésticos. Si te dedicas a la reparación de licuadoras y enseres menores, en Directo podrás encontrar diafragmas, cuchillas, coples, vasos (de plástico y de cristal), carbones y apagadores, entre otros."
      ]
      Licuadoras
  , InfoPage "motores-y-bombas" "Motores y Bombas"
      "Asesoría profesional en refacciones para motores y bombas"
      [ "En Directo encontrarás bombas monofásicas marca Siemens de ¼ a 3 hp y motores monofásicos de ½ a 2 hp Siemens, así como sus refacciones."
      ]
      MotoresYBombas
  ]

infoBySlug :: Text -> Maybe InfoPage
infoBySlug s = find ((== s) . ipSlug) infoPages

-- ── hash routing ────────────────────────────────────────────────────────

viewToHash :: View -> Text
viewToHash = \case
  VInicio       -> "/"
  VInfo s       -> "/" <> s
  VTienda mc    -> "/tienda" <> maybe "" (\c -> "?categoria=" <> tshow c) mc
  VProducto s   -> "/producto/" <> s
  VContacto     -> "/contacto"
  VCarrito      -> "/carrito"
  VCheckout     -> "/checkout"
  VConfirmacion -> "/confirmacion"
  VCuenta       -> "/cuenta"
  VPago k r     -> "/pago/" <> k <> "?ref=" <> r

hashToView :: Text -> View
hashToView h0 =
  let h = fromMaybe h0 (T.stripPrefix "#" h0)
  in case () of
    _ | Just pr <- parsePayHash h                     -> uncurry VPago pr
      | "/cuenta" `T.isPrefixOf` h                    -> VCuenta
      | h == "/carrito"                               -> VCarrito
      | h == "/contacto"                              -> VContacto
      | Just rest <- T.stripPrefix "/producto/" h     -> VProducto rest
      | "/tienda" `T.isPrefixOf` h                    ->
          let q = T.drop 1 (T.dropWhile (/= '?') h)
          in VTienda (T.stripPrefix "categoria=" q >>= categoryFromText)
      | Just ip <- T.stripPrefix "/" h >>= infoBySlug . T.takeWhile (/= '?')
                                                      -> VInfo (ipSlug ip)
      | otherwise                                     -> VInicio

parsePayHash :: Text -> Maybe (Text, Text)
parsePayHash h = do
  rest <- T.stripPrefix "/pago/" h
  let (kind, query) = T.breakOn "?" rest
      ref = fromMaybe "" (T.stripPrefix "?ref=" query)
  if kind `elem` ["exito", "error", "pendiente"] && not (T.null ref)
    then Just (kind, ref)
    else Nothing

-- ── cart ────────────────────────────────────────────────────────────────

type Cart = Map Int64 Int

data CartOp
  = AddQty Int64 Int
  | SetQty Int64 Int
  | Remove Int64
  | Clear

applyOp :: CartOp -> Cart -> Cart
applyOp = \case
  AddQty pid q -> M.insertWith (+) pid q
  SetQty pid q -> if q <= 0 then M.delete pid else M.insert pid q
  Remove pid   -> M.delete pid
  Clear        -> const M.empty

-- ── shared bits ─────────────────────────────────────────────────────────

telHref :: Text
telHref = "tel:" <> T.filter isDigit (stPhone store)

brandLabel :: Product -> Text
brandLabel p = if T.null (brand p) then "Genérica / multimarca" else brand p

disabledIf :: Bool -> Map Text Text
disabledIf b = if b then "disabled" =: "disabled" else mempty

-- | Primary button, disabled while the form is invalid or a request is in flight.
ctaAttrs :: Bool -> Bool -> Map Text Text
ctaAttrs ok busy = "class" =: "cta" <> disabledIf (not ok || busy)

-- | Render a view inside a container hidden unless the predicate holds.
viewShell :: MonadWidget t m => Dynamic t View -> (View -> Bool) -> m a -> m a
viewShell viewDyn isMe = elDynAttr "div" (attrs <$> viewDyn)
  where attrs v = "class" =: "vista" <> if isMe v then mempty else "style" =: "display:none"

-- ── main widget ─────────────────────────────────────────────────────────

bodyW :: MonadWidget t m => m ()
bodyW = do
  hash <- locationHash
  let initialView = hashToView hash

  storedCart <- localStorageGet "directo-cart"
  let initialCart = case initialView of
        -- back from a successful payment: the cart was purchased
        VPago "exito" _ -> M.empty
        _ -> fromMaybe M.empty (storedCart >>= decodeStrict . TE.encodeUtf8)

  pb <- getPostBuild
  productsE <- getAndDecode (("/api/products" :: Text) <$ pb)
  productsDyn <- holdDyn [] (fromMaybe [] <$> productsE)

  -- signed-in customer (Nothing until /api/me answers)
  meRespE <- performRequestAsync (getJson "/api/me" <$ pb)
  authCfgE <- getAndDecode (("/api/auth/config" :: Text) <$ pb)
  providersDyn <- holdDyn [] (maybe [] acProviders <$> authCfgE)
  payCfgE <- getAndDecode (("/api/payment-config" :: Text) <$ pb)
  payProvidersDyn <- holdDyn [] (maybe [] pcProviders <$> payCfgE)

  rec
    userDyn <- holdDyn Nothing $ leftmost
      [ (decodeXhr :: XhrResponse -> Maybe UserInfo) <$> meRespE
      , Nothing <$ loggedOutE
      ]

    viewDyn <- holdDyn initialView navE
    -- reflect navigation in the URL (shareable deep links)
    performEvent_ $ setLocationHash . viewToHash <$> navE

    cartDyn <- foldDyn applyOp initialCart opsE
    -- persist every change
    performEvent_ $ localStorageSet "directo-cart" . TE.decodeUtf8 . BL.toStrict . encode <$> updated cartDyn

    navTopE            <- header cartDyn userDyn
    (navIniE, opsIniE) <- viewShell viewDyn (== VInicio) (inicio productsDyn)
    (navInfoE, opsInfoE) <- viewShell viewDyn isInfo (infoPage viewDyn productsDyn)
    (navTdaE, opsTdaE) <- viewShell viewDyn isTienda (tienda viewDyn productsDyn)
    (navPrdE, opsPrdE) <- viewShell viewDyn isProducto (producto viewDyn productsDyn)
    viewShell viewDyn (== VContacto) contacto
    (navCarE, opsCarE) <- viewShell viewDyn (== VCarrito) (carrito productsDyn cartDyn)
    (navChkE, opsChkE, confRefE) <-
      viewShell viewDyn (== VCheckout) (checkout cartDyn userDyn payProvidersDyn)
    confRefDyn <- holdDyn "" confRefE
    navConfE   <- viewShell viewDyn (== VConfirmacion) (confirmacion confRefDyn)
    loggedOutE <- viewShell viewDyn (== VCuenta) (cuenta userDyn providersDyn)
    navPagoE   <- viewShell viewDyn isPago (pago initialView)
    footNavE   <- footer

    let navE = leftmost [ navTopE, navIniE, navInfoE, navTdaE, navPrdE
                        , navCarE, navChkE, navConfE, navPagoE, footNavE ]
        opsE = leftmost [opsIniE, opsInfoE, opsTdaE, opsPrdE, opsCarE, opsChkE]
  pure ()
  where
    isInfo     = \case VInfo _     -> True; _ -> False
    isTienda   = \case VTienda _   -> True; _ -> False
    isProducto = \case VProducto _ -> True; _ -> False
    isPago     = \case VPago _ _   -> True; _ -> False

-- ── header ──────────────────────────────────────────────────────────────

header :: MonadWidget t m
       => Dynamic t Cart -> Dynamic t (Maybe UserInfo) -> m (Event t View)
header cartDyn userDyn = elClass "header" "cabecera" $ elClass "div" "cabecera-in" $ do
  (logoE, _) <- elAttr' "a" ("class" =: "logo" <> "href" =: "#/") $ do
    elClass "span" "logo-marca display" $ text "Directo"
    elClass "span" "logo-sub" $ text "Refacciones para electrodomésticos · Querétaro"

  navE <- elClass "nav" "navprincipal" $ do
    iniE <- navLink "Inicio" VInicio
    refE <- elClass "div" "menu-refacciones" $ do
      elClass "button" "navlink menu-btn" $ do
        text "Refacciones"
        elClass "span" "caret" $ text "▾"
      elClass "div" "menu-lista" $
        leftmost <$> mapM (\ip -> navLink (ipNav ip) (VInfo (ipSlug ip))) infoPages
    tdaE <- navLink "Tienda" (VTienda Nothing)
    conE <- navLink "Contacto" VContacto
    pure (leftmost [iniE, refE, tdaE, conE])

  accE <- elClass "div" "cabecera-acciones" $ do
    elAttr "a" ("class" =: "tel mono" <> "href" =: telHref) $ text (stPhone store)
    (ctaBtn, _) <- elAttr' "button" ("class" =: "navlink cuenta-btn") $
      dynText (maybe "Entrar" (T.takeWhile (/= ' ') . uiName) <$> userDyn)
    (carBtn, _) <- elAttr' "button" ("class" =: "carrito-btn") $ do
      text "Carrito"
      dyn_ $ ffor (M.foldr (+) 0 <$> cartDyn) $ \k ->
        when (k > 0) $ elClass "span" "cartbadge" $ text (tshow k)
    pure $ leftmost [VCuenta <$ domEvent Click ctaBtn, VCarrito <$ domEvent Click carBtn]

  pure $ leftmost [VInicio <$ domEvent Click logoE, navE, accE]
  where
    navLink label v = do
      (e, _) <- elAttr' "button" ("class" =: "navlink") $ text label
      pure (v <$ domEvent Click e)

-- ── inicio ──────────────────────────────────────────────────────────────

inicio :: MonadWidget t m => Dynamic t [Product] -> m (Event t View, Event t CartOp)
inicio productsDyn = do
  -- hero
  heroE <- elClass "section" "hero" $ elClass "div" "hero-in" $ do
    elClass "p" "eyebrow hero-eyebrow" $ text "Desde 1983 · Querétaro, Qro."
    elClass "h1" "display hero-titulo" $
      text "Refacciones para electrodomésticos a los precios más accesibles"
    elClass "p" "hero-sub" $
      text "Piezas originales para las marcas GE, Easy, Whirlpool, Acros, LG, Daewoo, Samsung, Westinghouse, Maytag y Koblenz — con asesoría técnica en el mostrador y envíos a todo México."
    elClass "div" "hero-ctas" $ do
      (tdaBtn, _) <- elAttr' "button" ("class" =: "cta") $ text "Ver tienda"
      (conBtn, _) <- elAttr' "button" ("class" =: "cta contorno claro") $ text "Contáctanos"
      pure $ leftmost [VTienda Nothing <$ domEvent Click tdaBtn, VContacto <$ domEvent Click conBtn]

  -- about
  elClass "section" "seccion" $ do
    elClass "p" "eyebrow" $ text "La casa"
    elClass "h2" "display seccion-titulo" $ text "Más de 43 años surtiendo el mostrador"
    elClass "div" "dos-cols" $ do
      el "div" $ do
        el "p" $ text "Somos una empresa mexicana con más de 43 años dedicados a la comercialización y distribución de refacciones para electrodomésticos, con disponibilidad de stock los 365 días del año y el precio más accesible del mercado."
        el "p" $ text "¡No busques más! Llámanos o visítanos para recibir asesoría técnica especializada y refacciones originales."
      elClass "div" "marcas" $
        forM_ [ "GE", "Easy", "Whirlpool", "Acros", "LG", "Daewoo"
              , "Samsung", "Westinghouse", "Maytag", "Koblenz" ] $ \b ->
          elClass "span" "marca-chip" $ text b

  -- specialties
  espE <- elClass "section" "seccion" $ do
    elClass "p" "eyebrow" $ text "Especialidades"
    elClass "h2" "display seccion-titulo" $ text "Lo que encuentras en el mostrador"
    elClass "div" "especialidades" $ leftmost <$> mapM especialidad
      [ ("Refacciones para refrigeradores", Just Refrigeradores)
      , ("Refacciones para lavadoras",      Just Lavadoras)
      , ("Gases refrigerantes",             Just Refrigeradores)
      , ("Gases ecológicos",                Just Refrigeradores)
      , ("Refacciones para licuadoras",     Just Licuadoras)
      , ("Refacciones para secadoras",      Just Secadoras)
      , ("Unidades condensadoras",          Just Refrigeradores)
      , ("Controles",                       Nothing)
      ]

  -- featured products
  (destE, addE) <- elClass "section" "seccion" $ do
    elClass "p" "eyebrow" $ text "Del catálogo"
    elClass "h2" "display seccion-titulo" $ text "Nuestros productos"
    (verE, cartE) <- elClass "div" "grid" $ fanEither <$>
      (switchHold never =<< dyn (ffor productsDyn $ \ps -> leftmost <$> mapM productCardFull (take 8 ps)))
    másE <- elClass "div" "centrado" $ do
      (btn, _) <- elAttr' "button" ("class" =: "cta contorno") $ text "Ver toda la tienda"
      pure (VTienda Nothing <$ domEvent Click btn)
    pure (leftmost [verE, másE], cartE)

  -- payment methods: what the online checkout takes vs the counter
  elClass "section" "seccion pagos" $ do
    elClass "p" "eyebrow" $ text "Formas de pago"
    elClass "h2" "display seccion-titulo" $ text "Aceptamos"
    elClass "p" "pagos-grupo" $ text "Paga en línea"
    elClass "div" "pagos-lista" $
      forM_ [ "Visa", "Mastercard", "AMEX", "Tarjeta de Débito"
            , "Apple Pay", "Google Pay", "Oxxo", "SPEI"
            , "Mercado Pago", "Meses sin intereses" ] $ \p ->
        elClass "span" "pago-chip" $ text p
    elClass "p" "pagos-grupo" $ text "En el mostrador"
    elClass "div" "pagos-lista" $
      forM_ [ "Efectivo", "Tarjeta de Crédito", "Tarjeta de Débito", "Carnet"
            , "Transferencia", "Depósito", "Cheque", "Vales", "PayPal", "CoDi"
            , "Seven Eleven", "Samsung Pay", "Claro Pay", "Baz" ] $ \p ->
        elClass "span" "pago-chip" $ text p

  pure (leftmost [heroE, espE, destE], addE)
  where
    especialidad (label, mc) = do
      (e, _) <- elAttr' "button" ("class" =: "especialidad") $ do
        elClass "span" "esp-marca" $ text "●"
        text label
      pure (VTienda mc <$ domEvent Click e)

-- ── info pages (las siete páginas de categoría) ─────────────────────────

infoPage :: MonadWidget t m
         => Dynamic t View -> Dynamic t [Product] -> m (Event t View, Event t CartOp)
infoPage viewDyn productsDyn = do
  let pageDyn = ffor viewDyn $ \case VInfo s -> infoBySlug s; _ -> Nothing
  fmap fanEither . switchHold never =<< dyn (ffor pageDyn $ \case
    Nothing -> pure never
    Just ip -> do
      elClass "section" "seccion" $ do
        elClass "p" "eyebrow" $ text ("Refacciones · " <> ipNav ip)
        elClass "h1" "display seccion-titulo" $ text (ipTitle ip)
        elClass "div" "prosa" $ forM_ (ipParas ip) (el "p" . text)
      elClass "section" "seccion" $ do
        elClass "p" "eyebrow" $ text "En existencia"
        let relDyn = filter ((== ipCat ip) . category) <$> productsDyn
        verE <- elClass "div" "grid" $ switchHold never =<< dyn (ffor relDyn $ \ps ->
          if null ps
            then never <$ elClass "p" "muted" (text "Consulta existencias de esta línea por teléfono o en el mostrador.")
            else leftmost <$> mapM productCardFull (take 8 ps))
        másE <- elClass "div" "centrado" $ do
          (btn, _) <- elAttr' "button" ("class" =: "cta contorno") $
            text ("Ver todo en " <> categoryLabel (ipCat ip))
          pure (VTienda (Just (ipCat ip)) <$ domEvent Click btn)
        pure (leftmost [verE, Left <$> másE]))

-- ── tienda ──────────────────────────────────────────────────────────────

tienda :: MonadWidget t m
       => Dynamic t View -> Dynamic t [Product] -> m (Event t View, Event t CartOp)
tienda viewDyn productsDyn = elClass "section" "seccion" $ do
  -- category selected via navigation (deep link or especialidad click)
  let navCatE = fmapMaybe (\case VTienda mc -> Just mc; _ -> Nothing) (updated viewDyn)
  elClass "p" "eyebrow" $ text "Catálogo completo"
  elClass "h1" "display seccion-titulo" $ text "Tienda"

  (searchDyn, catDyn) <- elClass "div" "controls" $ do
    ti <- inputElement $ def & inputAttrs .~
      ("class" =: "search" <> "placeholder" =: "Buscar por nombre, marca o SKU…" <> "aria-label" =: "Buscar producto")
    catD <- elClass "div" "pills" $ mdo
      allE  <- pill selDyn Nothing "Todas"
      catEs <- mapM (\c -> pill selDyn (Just c) (categoryLabel c)) allCategories
      selDyn <- holdDyn Nothing (leftmost (allE : catEs ++ [navCatE]))
      pure selDyn
    pure (_inputElement_value ti, catD)

  let visibleDyn = filterProducts <$> productsDyn <*> searchDyn <*> catDyn
  resE <- elClass "div" "grid" $ switchHold never =<< dyn (ffor visibleDyn $ \ps ->
    if null ps
      then never <$ elClass "p" "muted" (text "No hay productos que coincidan. Llámanos: seguro lo tenemos en el mostrador.")
      else leftmost <$> mapM productCardFull ps)
  pure (fanEither resE)
  where
    pill catD mc label = do
      let attrs = ffor catD $ \sel -> "class" =: (if sel == mc then "pill on" else "pill")
      (e, _) <- elDynAttr' "button" attrs (text label)
      pure (mc <$ domEvent Click e)

filterProducts :: [Product] -> Text -> Maybe Category -> [Product]
filterProducts ps q mc =
  [ p | p <- ps
      , maybe True (== category p) mc
      , T.null ql || any ((ql `T.isInfixOf`) . T.toLower) [name p, brand p, sku p]
  ]
  where ql = T.toLower (T.strip q)

-- | The "ficha de almacén": photo with SKU tag, category stamp, name,
-- brand, mono price, and add-to-cart. Left = navigate, Right = cart op.
productCardFull :: MonadWidget t m => Product -> m (Event t (Either View CartOp))
productCardFull p = elClass "div" "card" $ do
  (fotoE, _) <- elAttr' "div" ("class" =: "foto") $ do
    elClass "span" "sku" $ text (sku p)
    case imageUrl p of
      Just u  -> elAttr "img" ("src" =: u <> "alt" =: name p <> "loading" =: "lazy") blank
      Nothing -> elClass "span" "sinfoto" $ text "Foto en mostrador"
  addE <- elClass "div" "cuerpo" $ do
    elClass "div" "cat" $ text (categoryLabel (category p))
    (nmE, _) <- elClass' "div" "nm" $ text (name p)
    elClass "div" "br" $ text (brandLabel p)
    elClass "div" "pr" $ text (mxn (priceCents p))
    elClass "div" "st" $ text $
      if stock p > 0 then "En existencia: " <> tshow (stock p) else "Agotado — pregunta en mostrador"
    (btn, _) <- elAttr' "button" (disabledIf (stock p <= 0)) $ text "Agregar al carrito"
    pure $ leftmost
      [ Right (AddQty (productId p) 1) <$ domEvent Click btn
      , Left (VProducto (slug p)) <$ domEvent Click nmE
      ]
  pure $ leftmost [addE, Left (VProducto (slug p)) <$ domEvent Click fotoE]

-- ── producto (detalle) ──────────────────────────────────────────────────

producto :: MonadWidget t m
         => Dynamic t View -> Dynamic t [Product] -> m (Event t View, Event t CartOp)
producto viewDyn productsDyn = do
  let prodDyn = ffor ((,) <$> viewDyn <*> productsDyn) $ \case
        (VProducto s, ps) -> find ((== s) . slug) ps
        _                 -> Nothing
  resEE <- dyn $ ffor ((,) <$> prodDyn <*> productsDyn) $ \case
    (Nothing, _) -> never <$ elClass "section" "seccion" (elClass "p" "muted" $ text "Producto no encontrado.")
    (Just p, ps) -> elClass "section" "seccion" $ do
      migas <- elClass "p" "eyebrow migas" $ do
        (tE, _) <- elClass' "a" "miga" $ text "Tienda"
        text " / "
        (cE, _) <- elClass' "a" "miga" $ text (categoryLabel (category p))
        text (" / " <> sku p)
        pure $ leftmost
          [ Left (VTienda Nothing) <$ domEvent Click tE
          , Left (VTienda (Just (category p))) <$ domEvent Click cE ]
      mainE <- elClass "div" "producto" $ do
        elClass "div" "producto-foto" $ case imageUrl p of
          Just u  -> elAttr "img" ("src" =: u <> "alt" =: name p) blank
          Nothing -> elClass "span" "sinfoto" $ text "Fotografía disponible en mostrador"
        elClass "div" "producto-info" $ do
          elClass "h1" "display producto-titulo" $ text (name p)
          elClass "p" "muted" $ text (brandLabel p)
          elClass "p" "producto-precio pr-mono" $ text (mxn (priceCents p))
          elClass "p" "st" $ text $
            if stock p > 0
              then "En existencia: " <> tshow (stock p) <> " piezas"
              else "Agotado — llámanos para apartar la siguiente entrega"
          qDyn <- elClass "div" "cantidad" $ mdo
            (dec, _) <- elAttr' "button" ("class" =: "qtybtn") $ text "−"
            elClass "span" "mono qty-n" $ dynText (tshow <$> qD)
            (inc, _) <- elAttr' "button" ("class" =: "qtybtn") $ text "+"
            qD <- foldDyn ($) 1 $ leftmost
              [ (\q -> max 1 (q - 1)) <$ domEvent Click dec
              , (\q -> min (max 1 (stock p)) (q + 1)) <$ domEvent Click inc ]
            pure qD
          (btn, _) <- elAttr' "button" ("class" =: "cta" <> disabledIf (stock p <= 0)) $ text "Agregar al carrito"
          pure $ Right . AddQty (productId p) <$> current qDyn <@ domEvent Click btn
      relE <- case take 4 [ r | r <- ps, category r == category p, productId r /= productId p ] of
        []  -> pure never
        rel -> do
          elClass "p" "eyebrow relacionados" $ text "También te puede servir"
          elClass "div" "grid" $ leftmost <$> mapM productCardFull rel
      pure (leftmost [migas, mainE, relE])
  fanEither <$> switchHold never resEE

-- ── contacto ────────────────────────────────────────────────────────────

contacto :: MonadWidget t m => m ()
contacto = elClass "section" "seccion" $ do
  elClass "p" "eyebrow" $ text "Contacto"
  elClass "h1" "display seccion-titulo" $
    text "¿Buscas refacciones para electrodomésticos? ¡Contáctanos!"
  elClass "div" "contacto-cols" $ do
    -- form
    elClass "div" "panel" $ do
      nameD  <- field "Nombre" id
      emailD <- field "Email" (inputAttrs .~ "type" =: "email")
      phoneD <- field "Teléfono" (inputAttrs .~ "type" =: "tel")
      msgD <- elClass "div" "field" $ do
        el "label" $ text "Mensaje"
        _textAreaElement_value <$> textAreaElement def
      rec
        let reqDyn = ContactReq <$> nameD <*> emailD <*> phoneD <*> msgD
            validDyn = all (isJust . nonEmpty) <$> sequence [nameD, emailD, msgD]
        (sendBtn, _) <- elDynAttr' "button" (ctaAttrs <$> validDyn <*> busyDyn) $ text "Enviar mensaje"
        let submitE = gate (current validDyn) (domEvent Click sendBtn)
        respE <- performRequestAsync (postJsonXhr "/api/contact" <$> current reqDyn <@ submitE)
        busyDyn <- holdDyn False (leftmost [True <$ submitE, False <$ respE])
      msgDyn <- holdDyn ("", "") $ leftmost
        [ ffor respE $ \r -> if _xhrResponse_status r < 400
            then ("ok", "Gracias por contactarnos. Nos pondremos en contacto contigo tan pronto como sea posible.")
            else ("error", "Ups, hubo un error al enviar tu mensaje. Por favor inténtalo de nuevo más tarde.")
        , ("", "") <$ submitE
        ]
      elDynAttr "p" (("class" =:) . fst <$> msgDyn) $ dynText (snd <$> msgDyn)
    -- info card
    elClass "div" "panel contacto-info" $ do
      elClass "p" "eyebrow" $ text "El mostrador"
      el "p" $ do
        el "strong" $ text (stName store)
        forM_ (stAddress store) $ \l -> el "br" blank >> text l
      elAttr "a" ("class" =: "cta contorno mapa" <> "href" =: stMapUrl store
               <> "target" =: "_blank" <> "rel" =: "noopener") $ text "Cómo llegar"
      elClass "table" "horario" $ el "tbody" $ forM_ (stHours store) $ \(d, h) ->
        el "tr" $ el "td" (text d) >> elClass "td" "mono" (text h)
      el "p" $ do
        elAttr "a" ("href" =: telHref <> "class" =: "mono") $ text (stPhone store)
        el "br" blank
        elAttr "a" ("href" =: ("mailto:" <> stEmail store)) $ text (stEmail store)

-- ── carrito ─────────────────────────────────────────────────────────────

carrito :: MonadWidget t m
        => Dynamic t [Product] -> Dynamic t Cart -> m (Event t View, Event t CartOp)
carrito productsDyn cartDyn = elClass "section" "seccion" $ do
  elClass "p" "eyebrow" $ text "Tu pedido"
  elClass "h1" "display seccion-titulo" $ text "Carrito"
  let linesDyn = cartLines <$> productsDyn <*> cartDyn

  opsE <- el "table" $ do
    el "thead" $ el "tr" $ forM_ ["Producto", "Precio", "Cantidad", "Subtotal", ""] (el "th" . text)
    el "tbody" $ switchHold never =<< dyn (ffor linesDyn $ \ls ->
      if null ls
        then never <$ el "tr" (elAttr "td" ("colspan" =: "5") $ elClass "span" "muted" $
               text "Tu carrito está vacío. Todo el catálogo te espera en la tienda.")
        else leftmost <$> mapM cartRow ls)

  elClass "div" "total" $ do
    text "Total: "
    el "b" $ dynText (mxn . sum . map (\(p, q) -> priceCents p * q) <$> linesDyn)

  (chkBtn, _) <- elAttr' "button" ("class" =: "cta") $ text "Proceder al pago"
  pure (VCheckout <$ gate (not . M.null <$> current cartDyn) (domEvent Click chkBtn), opsE)

cartLines :: [Product] -> Cart -> [(Product, Int)]
cartLines ps cart = mapMaybe (\p -> (p,) <$> M.lookup (productId p) cart) ps

cartRow :: MonadWidget t m => (Product, Int) -> m (Event t CartOp)
cartRow (p, q) = el "tr" $ do
  el "td" $ text (name p)
  elClass "td" "mono" $ text (mxn (priceCents p))
  qtyE <- el "td" $ do
    (dec, _) <- elAttr' "button" ("class" =: "qtybtn") $ text "−"
    elClass "span" "mono" $ text ("  " <> tshow q <> "  ")
    (inc, _) <- elAttr' "button" ("class" =: "qtybtn") $ text "+"
    pure $ leftmost
      [ SetQty (productId p) (q - 1) <$ domEvent Click dec
      , SetQty (productId p) (min (stock p) (q + 1)) <$ domEvent Click inc
      ]
  elClass "td" "mono" $ text (mxn (priceCents p * q))
  remE <- el "td" $ do
    (rm, _) <- elAttr' "button" ("class" =: "danger") $ text "Quitar"
    pure (Remove (productId p) <$ domEvent Click rm)
  pure (leftmost [qtyE, remE])

-- ── checkout ────────────────────────────────────────────────────────────

checkout :: MonadWidget t m
         => Dynamic t Cart -> Dynamic t (Maybe UserInfo) -> Dynamic t [Text]
         -> m (Event t View, Event t CartOp, Event t Text)
checkout cartDyn userDyn payProvidersDyn = elClass "section" "seccion" $ do
  elClass "p" "eyebrow" $ text "Último paso"
  elClass "h1" "display seccion-titulo" $ text "Datos de envío"
  elClass "p" "muted" $ text "Enviamos a todo México por DHL desde Querétaro."

  -- prefill from the signed-in account (fires on login and at startup)
  let prefillE = fmapMaybe id (updated userDyn)

  (reqDyn, validDyn) <- elClass "div" "panel" $ do
    (nameD, emailD, phoneD) <- elClass "div" "formgrid" $ (,,)
      <$> field "Nombre completo *" (inputElementConfig_setValue .~ (uiName <$> prefillE))
      <*> field "Correo electrónico *"
            ((inputAttrs .~ "type" =: "email") . (inputElementConfig_setValue .~ (uiEmail <$> prefillE)))
      <*> field "Teléfono *" (inputAttrs .~ "type" =: "tel")
    (calleD, numD, colD, cpD) <- elClass "div" "formgrid" $ (,,,)
      <$> field "Calle *" id <*> field "Número *" id <*> field "Colonia *" id <*> field "Código postal *" id
    (ciuD, estD, refD) <- elClass "div" "formgrid" $ (,,)
      <$> field "Ciudad *" id <*> field "Estado *" id <*> field "Referencias (opcional)" id
    -- payment-method chooser, only when there is a choice (else the backend picks)
    chosenDyn <- fmap join . holdDyn (constDyn Nothing) =<< dyn (ffor payProvidersDyn $ \case
      ps@(p0 : _ : _) -> do
        elClass "div" "field" $ el "label" $ text "Método de pago"
        elClass "div" "metodos" $ mdo
          es <- mapM (metodoCard selD) ps
          selD <- holdDyn p0 (leftmost es)
          pure (Just <$> selD)
      _ -> pure (constDyn Nothing))

    let addrDyn = ShippingAddress <$> calleD <*> numD <*> colD <*> cpD <*> ciuD <*> estD <*> (nonEmpty <$> refD)
        itemsDyn = map (uncurry CartItem) . M.toList <$> cartDyn
        reqD = CheckoutReq <$> nameD <*> emailD <*> phoneD <*> addrDyn <*> itemsDyn <*> chosenDyn
        validD = (&&)
          <$> (all (isJust . nonEmpty) <$> sequence [nameD, emailD, phoneD, calleD, numD, colD, cpD, ciuD, estD])
          <*> (not . M.null <$> cartDyn)
    pure (reqD, validD)

  rec
    (payBtn, _) <- elDynAttr' "button" (ctaAttrs <$> validDyn <*> busyDyn) $ text "Continuar al pago"
    let submitE = gate (current validDyn) (domEvent Click payBtn)
    respE <- performRequestAsync (postJsonXhr "/api/orders" <$> current reqDyn <@ submitE)
    busyDyn <- holdDyn False (leftmost [True <$ submitE, False <$ respE])

  let checkoutRespE = fmapMaybe (decodeXhr :: XhrResponse -> Maybe CheckoutResp) respE
      -- a hosted checkout URL means leave the SPA; none means an offline order
      (offlineE, redirectE) = fanEither $ ffor checkoutRespE $ \cr -> maybe (Left (orderRef cr)) Right (initPoint cr)
  errDyn <- holdDyn "" $ leftmost
    [ "No se pudo registrar el pedido. Revisa los datos e inténtalo de nuevo."
        <$ ffilter ((>= 400) . _xhrResponse_status) respE
    , "" <$ submitE
    ]
  elClass "p" "error" $ dynText errDyn
  performEvent_ (redirectTo <$> redirectE)
  pure (VConfirmacion <$ offlineE, Clear <$ offlineE, offlineE)
  where
    metodoCard selD p = do
      let (titulo, sub) = case p of
            "stripe"      -> ("Tarjeta, Apple Pay o Google Pay", "Procesado por Stripe")
            "mercadopago" -> ("Mercado Pago", "Tarjetas, OXXO, SPEI y meses sin intereses")
            other         -> (other, "")
          attrs = ffor selD $ \sel ->
            "type" =: "button" <> "class" =: (if sel == p then "metodo on" else "metodo")
      (e, _) <- elDynAttr' "button" attrs $ do
        elClass "span" "metodo-titulo" $ text titulo
        elClass "span" "metodo-sub" $ text sub
      pure (p <$ domEvent Click e)

-- ── confirmación (sin pago en línea) ────────────────────────────────────

confirmacion :: MonadWidget t m => Dynamic t Text -> m (Event t View)
confirmacion refDyn = elClass "section" "seccion" $ elClass "div" "panel" $ do
  elClass "h2" "h2" $ text "¡Pedido registrado!"
  el "p" $ do
    text "Tu número de pedido es "
    elClass "strong" "mono" $ dynText refDyn
    text "."
  elClass "p" "muted" $
    text "El pago en línea no está disponible en este entorno. Nos pondremos en contacto contigo para coordinar el pago y el envío."
  (btn, _) <- elAttr' "button" ("class" =: "cta") $ text "Volver a la tienda"
  pure (VTienda Nothing <$ domEvent Click btn)

-- ── cuenta (inicio de sesión social y mis pedidos) ──────────────────────

providerLabel :: Text -> Text
providerLabel = \case
  "google"   -> "Google"
  "facebook" -> "Facebook"
  other      -> other

-- | Login screen (provider buttons) or, when signed in, profile + order
-- history. Returns the logged-out event.
cuenta :: MonadWidget t m
       => Dynamic t (Maybe UserInfo) -> Dynamic t [Text] -> m (Event t ())
cuenta userDyn providersDyn = elClass "section" "seccion" $
  switchHold never =<< dyn (ffor ((,) <$> userDyn <*> providersDyn) $ \case
    (Nothing, providers) -> never <$ elClass "div" "panel" (do
      elClass "h2" "h2" $ text "Iniciar sesión"
      if null providers
        then elClass "p" "muted" $
          text "El inicio de sesión no está disponible en este entorno (sin credenciales de proveedor)."
        else do
          elClass "p" "muted" $ text "Inicia sesión para guardar tus datos y consultar tus pedidos."
          elClass "div" "rowbtns" $ forM_ providers $ \p -> do
            (btn, _) <- elAttr' "button" ("class" =: "cta") $ text ("Continuar con " <> providerLabel p)
            performEvent_ $ redirectTo ("/api/auth/" <> p <> "/login") <$ domEvent Click btn)

    (Just user, _) -> elClass "div" "panel" $ do
      elClass "h2" "h2" $ text ("Hola, " <> uiName user)
      elClass "p" "muted" $ text (uiEmail user)
      (outBtn, _) <- elClass "div" "rowbtns" $ elAttr' "button" mempty $ text "Cerrar sesión"
      outRespE <- performRequestAsync (postEmptyXhr "/api/logout" <$ domEvent Click outBtn)

      elClass "h2" "h2" $ text "Mis pedidos"
      pb <- getPostBuild
      ordersE <- getAndDecode (("/api/my-orders" :: Text) <$ pb)
      ordersDyn <- holdDyn [] (fromMaybe [] <$> ordersE)
      el "table" $ do
        el "thead" $ el "tr" $ forM_ ["Pedido", "Fecha", "Total", "Estado", "Guía DHL"] (el "th" . text)
        el "tbody" $ dyn_ $ ffor ordersDyn $ \os ->
          if null os
            then el "tr" $ elAttr "td" ("colspan" =: "5") $ elClass "span" "muted" $ text "Aún no tienes pedidos."
            else forM_ os $ \o -> el "tr" $ do
              elClass "td" "mono" $ el "strong" $ text (osRef o)
              el "td" $ text (fmtDay (osCreatedAt o))
              elClass "td" "mono" $ text (mxn (osTotalCents o))
              el "td" $ statusBadge (osStatus o)
              elClass "td" "mono" $ text (fromMaybe "—" (osWaybill o))
      pure (() <$ outRespE))

-- ── resultado de pago (back-urls del checkout alojado) ──────────────────

pago :: MonadWidget t m => View -> m (Event t View)
pago (VPago kind ref) = elClass "section" "seccion" $ do
  elClass "div" "panel" $ do
    elClass "h2" "h2" $ text $ case kind of
      "exito"     -> "¡Gracias por tu compra!"
      "pendiente" -> "Pago en proceso"
      _           -> "El pago no se completó"
    el "p" $ text "Pedido " >> elClass "strong" "mono" (text ref)
    -- poll while the provider settles the payment
    tickE <- tickLossyFromPostBuildTime 3
    statusDyn <- holdDyn Nothing =<< getAndDecode (("/api/orders/" <> ref <> "/status") <$ tickE)
    el "p" $ do
      text "Estado actual: "
      el "strong" $ dynText (maybe "consultando…" orderStatusLabel <$> statusDyn)
    elClass "p" "muted" $ text $ case kind of
      "exito" -> "Recibirás la confirmación del envío por correo."
      _       -> "Si el pago no se concreta, puedes intentarlo de nuevo desde la tienda."
  (btn, _) <- elAttr' "button" ("class" =: "cta") $ text "Volver a la tienda"
  pure (VTienda Nothing <$ domEvent Click btn)
pago _ = pure never

-- ── footer ──────────────────────────────────────────────────────────────

footer :: MonadWidget t m => m (Event t View)
footer = elClass "footer" "pie" $ elClass "div" "pie-in" $ do
  elClass "div" "pie-col" $ do
    elClass "p" "display pie-marca" $ text "Directo"
    elClass "p" "pie-txt" $
      text "Refacciones para electrodomésticos originales, al mejor precio de Querétaro desde hace más de 43 años."
  elClass "div" "pie-col" $ do
    elClass "p" "eyebrow claro" $ text "El mostrador"
    elClass "p" "pie-txt" $ sequence_ (intersperse (el "br" blank) (map text (stAddress store)))
    elAttr "a" ("class" =: "pie-link" <> "href" =: stMapUrl store
             <> "target" =: "_blank" <> "rel" =: "noopener") $ text "Cómo llegar"
  elClass "div" "pie-col" $ do
    elClass "p" "eyebrow claro" $ text "Horario"
    elClass "p" "pie-txt mono" $ forM_ (stHours store) $ \(d, h) ->
      text (T.justifyLeft 11 ' ' d <> h) >> el "br" blank
  elClass "div" "pie-col" $ do
    elClass "p" "eyebrow claro" $ text "Contacto"
    elAttr "a" ("class" =: "pie-link mono" <> "href" =: telHref) $ text (stPhone store)
    el "br" blank
    elAttr "a" ("class" =: "pie-link" <> "href" =: ("mailto:" <> stEmail store)) $ text (stEmail store)
    el "br" blank
    (e, _) <- elClass' "a" "pie-link" $ text "Escríbenos"
    pure (VContacto <$ domEvent Click e)
