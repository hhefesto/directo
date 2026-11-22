-- | directo — admin panel SPA.
--
-- Five tabs: Dashboard (KPIs + queue of in-process orders), Pedidos
-- (full order management), Productos (catalog CRUD), Clientes
-- (customers aggregated from orders, with purchase history) and
-- Mensajes (contact-form inbox).
module Main where

import           Control.Monad  (forM, forM_, void)
import           Data.Int       (Int64)
import           Data.Maybe     (fromMaybe, isJust, isNothing)
import           Data.Text      (Text)
import qualified Data.Text      as T
import           Data.Text.Read (decimal)
import           Reflex.Dom

import           Common
import           Directo.Types

main :: IO ()
main = mainWidget bodyW

-- | Loading → panel or login; login → panel; panel → login on logout.
bodyW :: MonadWidget t m => m ()
bodyW = void (workflow loading)
  where
    loading = Workflow $ do
      pb <- getPostBuild
      meE <- performRequestAsync (getJson "/api/admin/me" <$ pb)
      elClass "p" "muted" $ text "Cargando…"
      pure ((), ffor meE $ \r -> if _xhrResponse_status r == 200 then panelW else login)
    login  = Workflow $ do okE  <- loginScreen; pure ((), panelW <$ okE)
    panelW = Workflow $ do outE <- panel;       pure ((), login <$ outE)

-- | Fires once for each successful (2xx) response.
okResp :: Reflex t => Event t XhrResponse -> Event t ()
okResp = void . ffilter ((< 300) . _xhrResponse_status)

loginScreen :: MonadWidget t m => m (Event t ())
loginScreen = elClass "div" "wrap" $ elClass "div" "panel" $ do
  elClass "h2" "h2" $ text "Administración — Directo"
  pwDyn <- field "Contraseña" (inputAttrs .~ "type" =: "password")
  (btn, _) <- elAttr' "button" ("class" =: "cta") $ text "Entrar"
  respE <- performRequestAsync
    (postJsonXhr "/api/admin/login" . LoginRequest <$> current pwDyn <@ domEvent Click btn)
  errDyn <- holdDyn "" $ ffor respE $ \r ->
    if _xhrResponse_status r == 200 then "" else "Contraseña incorrecta."
  elClass "p" "error" $ dynText errDyn
  pure (okResp respE)

-- ── panel ───────────────────────────────────────────────────────────────

data Tab = TabDashboard | TabPedidos | TabProductos | TabClientes | TabMensajes
  deriving Eq

-- | Tab bar plus the five (always mounted) tabs; returns the logout event.
panel :: MonadWidget t m => m (Event t ())
panel = do
  (tabE, outE) <- elClass "header" "topbar" $ do
    elClass "div" "brand" $ do
      text "Directo · Admin"
      el "small" $ text "Pedidos, productos, clientes y mensajes"
    elClass "div" "spacer" blank
    es <- forM [ ("Dashboard", TabDashboard), ("Pedidos", TabPedidos), ("Productos", TabProductos)
               , ("Clientes", TabClientes), ("Mensajes", TabMensajes) ] $ \(label, t) -> do
      (b, _) <- elAttr' "button" ("class" =: "navbtn") $ text label
      pure (t <$ domEvent Click b)
    (outBtn, _) <- elAttr' "button" ("class" =: "navbtn") $ text "Salir"
    logoutE <- performRequestAsync (postEmptyXhr "/api/admin/logout" <$ domEvent Click outBtn)
    pure (leftmost es, () <$ logoutE)
  tabDyn <- holdDyn TabDashboard tabE
  forM_ [ (TabDashboard, dashboardTab), (TabPedidos, pedidosTab), (TabProductos, productosTab)
        , (TabClientes, clientesTab), (TabMensajes, mensajesTab) ] $ \(t, w) ->
    elDynAttr "div" (tabAttrs t <$> tabDyn) w
  pure outE
  where
    tabAttrs me t = "class" =: "wrap" <> if t == me then mempty else "style" =: "display:none"

kpi :: MonadWidget t m => Text -> Dynamic t Text -> m ()
kpi label valDyn = elClass "div" "kpi" $ do
  elClass "div" "n" $ dynText valDyn
  elClass "div" "l" $ text label

-- ── dashboard ───────────────────────────────────────────────────────────

-- | KPIs over all orders plus the action queue: everything the store
-- still owes the customer (not yet shipped, or shipped but not closed).
dashboardTab :: MonadWidget t m => m ()
dashboardTab = do
  pb <- getPostBuild
  rec
    ordersE <- getAndDecode (("/api/admin/orders" :: Text) <$ leftmost [() <$ pb, actionDoneE])
    ordersDyn <- holdDyn [] (fromMaybe [] <$> ordersE)

    elClass "div" "kpis" $ do
      let tally sts = tshow . length . filter ((`elem` sts) . osStatus) <$> ordersDyn
      kpi "Por enviar (pagados)" (tally [Paid])
      kpi "Pago pendiente" (tally [Created, PendingPayment])
      kpi "En tránsito" (tally [Shipped])
      kpi "Cobrado (MXN)" $ ffor ordersDyn $ \os ->
        centsToMxn $ sum [ osTotalCents o | o <- os, osStatus o `elem` [Paid, Shipped, Completed] ]

    elClass "h2" "h2" $ text "Pedidos en proceso"
    elClass "p" "muted" $
      text "Pedidos que aún requieren acción: confirmar pago, generar guía y enviar, o cerrar la entrega."
    let queueDyn = filter ((`elem` [Created, PendingPayment, Paid, Shipped]) . osStatus) <$> ordersDyn
    actionDoneE <- ordersBoard queueDyn "Nada pendiente. Todos los pedidos están completados."
  pure ()

-- | Order table + selectable detail (shared by dashboard, pedidos and
-- clientes). Returns an event firing after any successful order mutation.
ordersBoard :: MonadWidget t m => Dynamic t [OrderSummary] -> Text -> m (Event t ())
ordersBoard ordersDyn emptyMsg = do
  rec
    selectE <- el "table" $ do
      el "thead" $ el "tr" $
        forM_ ["Pedido", "Fecha", "Cliente", "Total", "Estado", "Guía DHL", ""] (el "th" . text)
      el "tbody" $ switchHold never =<< dyn (ffor ordersDyn $ \os ->
        if null os
          then never <$ el "tr" (elAttr "td" ("colspan" =: "7") $ elClass "span" "muted" $ text emptyMsg)
          else leftmost <$> mapM orderRow os)

    selDyn <- holdDyn Nothing (Just <$> selectE)
    let detailFetchE = leftmost
          [ fmapMaybe id (updated selDyn)
          , attachWithMaybe (\sel _ -> sel) (current selDyn) actionDoneE
          ]
    detailE <- getAndDecode ((\oid -> "/api/admin/orders/" <> tshow oid) <$> detailFetchE)
    detailDyn <- holdDyn Nothing detailE
    actionDoneE <- switchHold never =<< dyn (orderDetail <$> detailDyn)
  pure actionDoneE

-- ── productos ───────────────────────────────────────────────────────────

productosTab :: MonadWidget t m => m ()
productosTab = do
  pb <- getPostBuild
  rec
    productsE <- getAndDecode (("/api/admin/products" :: Text) <$ leftmost [() <$ pb, mutatedE])
    productsDyn <- holdDyn [] (fromMaybe [] <$> productsE)

    elClass "div" "kpis" $ do
      kpi "SKUs activos" (tshow . length . filter active <$> productsDyn)
      kpi "Piezas en stock" (tshow . sum . map stock . filter active <$> productsDyn)

    -- edit/create form (rebuilt when the editing target changes)
    editDyn <- holdDyn Nothing (leftmost [Just <$> editReqE, Nothing <$ mutatedE])
    mutatedE <- elClass "div" "panel" $ switchHold never =<< dyn (productForm <$> editDyn)

    editReqE <- el "table" $ do
      el "thead" $ el "tr" $
        forM_ ["SKU", "Producto", "Categoría", "Marca", "Precio", "Stock", "Activo", ""] (el "th" . text)
      el "tbody" $ switchHold never =<< dyn (ffor productsDyn $ \ps -> leftmost <$> mapM productRow ps)
  pure ()

productRow :: MonadWidget t m => Product -> m (Event t Product)
productRow p = el "tr" $ do
  elClass "td" "mono" $ text (sku p)
  el "td" $ text (name p)
  el "td" $ text (categoryLabel (category p))
  el "td" $ text (brand p)
  elClass "td" "mono" $ text (mxn (priceCents p))
  elClass "td" "mono" $ text (tshow (stock p))
  el "td" $ text (if active p then "Sí" else "No")
  el "td" $ do
    (btn, _) <- elAttr' "button" ("class" =: "pill") $ text "Editar"
    pure (p <$ domEvent Click btn)

-- | Create (Nothing) or edit (Just p). Returns an event that fires after a
-- successful save/deactivate so the caller refetches.
productForm :: MonadWidget t m => Maybe Product -> m (Event t ())
productForm mp = do
  elClass "h2" "h2" $ text (maybe "Nuevo producto" (("Editar: " <>) . name) mp)
  let ini f dflt = maybe dflt f mp
      initial v = inputElementConfig_initialValue .~ v
  (skuD, slugD, nameD, brandD) <- elClass "div" "formgrid" $ (,,,)
    <$> field "SKU" (initial (ini sku ""))
    <*> field "Slug (URL)" (initial (ini slug ""))
    <*> field "Nombre" (initial (ini name ""))
    <*> field "Marca" (initial (ini brand ""))
  (catD, priceD, stockD, weightD) <- elClass "div" "formgrid" $ (,,,)
    <$> categoryField (ini category Otros)
    <*> field "Precio (MXN, ej. 495.00)" (initial (ini (centsToMxn . priceCents) ""))
    <*> field "Stock" (initial (ini (tshow . stock) "0"))
    <*> field "Peso (gramos)" (initial (ini (maybe "" tshow . weightGrams) ""))
  (imgD, activeD) <- elClass "div" "formgrid" $ (,)
    <$> field "Imagen (URL, ej. /static/products/DIR-0001.jpg)" (initial (ini (fromMaybe "" . imageUrl) ""))
    <*> elClass "div" "field" (do
          el "label" $ text "Activo"
          cb <- inputElement $ def
            & inputAttrs .~ "type" =: "checkbox"
            & inputElementConfig_initialChecked .~ ini active True
          pure (_inputElement_checked cb))

  let inputDyn = mkInput <$> skuD <*> slugD <*> nameD <*> brandD <*> catD
                         <*> priceD <*> stockD <*> weightD <*> imgD <*> activeD

  (saveE, deleteE) <- elClass "div" "rowbtns" $ do
    (sv, _) <- elAttr' "button" ("class" =: "cta") $
      text (maybe "Crear producto" (const "Guardar cambios") mp)
    delE <- case mp of
      Nothing -> pure never
      Just p  -> do
        (dl, _) <- elAttr' "button" mempty $ text "Desactivar"
        pure (productId p <$ domEvent Click dl)
    pure (domEvent Click sv, delE)

  saveRespE <- performRequestAsync $ ffor (current inputDyn <@ saveE) $ \inp -> case mp of
    Nothing -> postJsonXhr "/api/admin/products" inp
    Just p  -> putJsonXhr ("/api/admin/products/" <> tshow (productId p)) inp
  delRespE <- performRequestAsync $ (\pid -> deleteXhr ("/api/admin/products/" <> tshow pid)) <$> deleteE

  errDyn <- holdDyn "" $ leftmost
    [ ffor saveRespE $ \r ->
        if _xhrResponse_status r < 300 then "" else "No se pudo guardar (verifica los campos)."
    , "" <$ saveE
    ]
  elClass "p" "error" $ dynText errDyn
  pure (leftmost [okResp saveRespE, () <$ delRespE])
  where
    mkInput s sl n b c pr st w im act = ProductInput
      { piSku         = T.strip s
      , piSlug        = T.strip sl
      , piName        = T.strip n
      , piCategory    = c
      , piBrand       = T.strip b
      , piPriceCents  = priceToCents pr
      , piStock       = fromMaybe 0 (readInt st)
      , piWeightGrams = readInt w
      , piImageUrl    = nonEmpty im
      , piActive      = act
      }
    -- "$1,234.50", "1234.5" and "1234" are all accepted
    priceToCents t =
      let (whole, frac) = T.breakOn "." (T.filter (`notElem` ("$, " :: String)) t)
      in fromMaybe 0 $ (\w f -> w * 100 + f) <$> readInt whole <*> readInt (T.take 2 (T.drop 1 frac <> "00"))
    categoryField initial = elClass "div" "field" $ do
      el "label" $ text "Categoría"
      dd <- selectElement (def & selectElementConfig_initialValue .~ tshow initial) $
        forM_ allCategories $ \c -> elAttr "option" ("value" =: tshow c) $ text (categoryLabel c)
      pure (fromMaybe Otros . categoryFromText <$> _selectElement_value (fst dd))

-- | A whole number; Nothing for anything else (including blank).
readInt :: Text -> Maybe Int
readInt t = case decimal (T.strip t) of
  Right (n, rest) | T.null rest -> Just n
  _                             -> Nothing

-- ── pedidos ─────────────────────────────────────────────────────────────

pedidosTab :: MonadWidget t m => m ()
pedidosTab = do
  pb <- getPostBuild
  rec
    filterDyn <- elClass "div" "controls" $ do
      el "span" $ text "Filtrar por estado:"
      dd <- selectElement (def & selectElementConfig_initialValue .~ "todos") $ do
        elAttr "option" ("value" =: "todos") $ text "Todos"
        forM_ [minBound .. maxBound :: OrderStatus] $ \s ->
          elAttr "option" ("value" =: orderStatusToText s) $ text (orderStatusLabel s)
      pure (_selectElement_value (fst dd))

    let urlDyn = ffor filterDyn $ \f ->
          if f == "todos" then "/api/admin/orders" else "/api/admin/orders?status=" <> f
    ordersE <- getAndDecode $ leftmost
      [ tag (current urlDyn) (leftmost [() <$ pb, actionDoneE]), updated urlDyn ]
    ordersDyn <- holdDyn [] (fromMaybe [] <$> ordersE)
    actionDoneE <- ordersBoard ordersDyn "Sin pedidos."
  pure ()

orderRow :: MonadWidget t m => OrderSummary -> m (Event t Int64)
orderRow o = el "tr" $ do
  elClass "td" "mono" $ el "strong" $ text (osRef o)
  el "td" $ text (fmtDay (osCreatedAt o))
  el "td" $ text (osCustomer o)
  elClass "td" "mono" $ text (mxn (osTotalCents o))
  el "td" $ statusBadge (osStatus o)
  elClass "td" "mono" $ text (fromMaybe "—" (osWaybill o))
  el "td" $ do
    (btn, _) <- elAttr' "button" ("class" =: "pill") $ text "Ver"
    pure (osId o <$ domEvent Click btn)

-- | Detail panel with state-machine actions and the DHL sheet. Returns an
-- event firing after any successful mutation.
orderDetail :: MonadWidget t m => Maybe OrderDetail -> m (Event t ())
orderDetail Nothing = never <$ elClass "p" "muted" (text "Selecciona un pedido para ver el detalle.")
orderDetail (Just d) = elClass "div" "panel" $ do
  let s      = odSummary d
      oid    = tshow (osId s)
      st     = osStatus s
      action = "/api/admin/orders/" <> oid <> "/"
  elClass "h2" "h2" $ do
    text ("Pedido " <> osRef s <> " — ")
    statusBadge st

  elClass "div" "formgrid" $ do
    elClass "div" "field" $ do
      el "label" $ text "Cliente"
      el "div" $ text (osCustomer s)
      elClass "div" "muted" $ text (odEmail d <> " · " <> odPhone d)
    elClass "div" "field" $ do
      el "label" $ text "Dirección de entrega"
      el "div" $ text (addressOneLine (odAddress d))
    elClass "div" "field" $ do
      el "label" $ text "Pago"
      el "div" $ text (fromMaybe "—" (odMpStatus d) <> maybe "" (" · " <>) (odMpPayment d))

  el "table" $ do
    el "thead" $ el "tr" $
      forM_ ["SKU", "Producto", "Cantidad", "Precio unitario", "Importe"] (el "th" . text)
    el "tbody" $ forM_ (odLines d) $ \l -> el "tr" $ do
      elClass "td" "mono" $ text (olProductSku l)
      el "td" $ text (olProductName l)
      elClass "td" "mono" $ text (tshow (olQuantity l))
      elClass "td" "mono" $ text (mxn (olUnitPriceCents l))
      elClass "td" "mono" $ text (mxn (olUnitPriceCents l * olQuantity l))
  elClass "div" "total" $ text "Total: " >> el "b" (text (mxn (osTotalCents s)))

  waybillDyn <- if st /= Paid then pure (constDyn "") else
    field "Número de guía DHL (al enviar)" (inputAttrs .~ "placeholder" =: "p. ej. 1234567890")
  actionE <- elClass "div" "rowbtns" $ do
    markPaidE <- actionButton (st `elem` [Created, PendingPayment]) "Marcar pagado" (action <> "mark-paid")
    shipE <- if st /= Paid then pure never else do
      (btn, _) <- elAttr' "button" mempty $ text "Marcar enviado"
      let clickE = gate (isJust . nonEmpty <$> current waybillDyn) (domEvent Click btn)
      okResp <$> performRequestAsync
        ((\w -> postJsonXhr (action <> "ship") (ShipReq (T.strip w))) <$> current waybillDyn <@ clickE)
    completeE <- actionButton (st == Shipped) "Completar" (action <> "complete")
    cancelE <- actionButton (st `elem` [Created, PendingPayment, Paid]) "Cancelar pedido" (action <> "cancel")
    pure (leftmost [markPaidE, shipE, completeE, cancelE])

  guiaSection st oid
  pure actionE
  where
    actionButton enabled label url
      | not enabled = pure never
      | otherwise = do
          (btn, _) <- elAttr' "button" mempty $ text label
          okResp <$> performRequestAsync (postEmptyXhr url <$ domEvent Click btn)

addressOneLine :: ShippingAddress -> Text
addressOneLine a = T.intercalate ", " $
  [ calle a <> " " <> numero a
  , "Col. " <> colonia a
  , "CP " <> codigoPostal a
  , ciudad a
  , estado a
  ] <> maybe [] (\r -> ["Ref: " <> r]) (referencias a)

-- | Fetch and render the printable/copyable DHL sheet.
guiaSection :: MonadWidget t m => OrderStatus -> Text -> m ()
guiaSection st oid
  | st `notElem` [Paid, Shipped, Completed] = pure ()
  | otherwise = do
      (btn, _) <- elClass "div" "rowbtns" $ elAttr' "button" mempty $ text "Generar guía DHL"
      guiaDyn <- holdDyn Nothing =<< getAndDecode (("/api/admin/orders/" <> oid <> "/guia") <$ domEvent Click btn)
      dyn_ $ ffor guiaDyn $ \case
        Nothing -> blank
        Just g  -> do
          let txt = guiaText g
          elClass "div" "guia" $ text txt
          elClass "div" "rowbtns noprint" $ do
            (pr, _) <- elAttr' "button" mempty $ text "Imprimir"
            performEvent_ (printPage <$ domEvent Click pr)
            (cp, _) <- elAttr' "button" mempty $ text "Copiar"
            performEvent_ (copyToClipboard txt <$ domEvent Click cp)

guiaText :: GuiaDhl -> Text
guiaText g = T.unlines $
  [ "═══ GUÍA DE ENVÍO DHL — DIRECTO ═══"
  , ""
  , "Referencia:      " <> gReference g
  , ""
  , "── REMITENTE ──"
  , stName store
  ] <> stAddress store <>
  [ "Tel: " <> stPhone store
  , ""
  , "── DESTINATARIO ──"
  , gRecipientName g
  , addressOneLine (gRecipientAddress g)
  , "Tel: " <> gRecipientPhone g
  , ""
  , "── CONTENIDO ──"
  ] <>
  [ "  " <> tshow (olQuantity l) <> " × " <> olProductName l <> " (" <> olProductSku l <> ")"
  | l <- gItems g
  ] <>
  [ ""
  , "Peso estimado:   " <> tshow (fromIntegral (gTotalWeightGrams g) / 1000 :: Double) <> " kg"
  , "Valor declarado: " <> mxn (gDeclaredValueCents g)
  ]

-- ── clientes ────────────────────────────────────────────────────────────

clientesTab :: MonadWidget t m => m ()
clientesTab = do
  pb <- getPostBuild
  customersE <- getAndDecode (("/api/admin/customers" :: Text) <$ pb)
  customersDyn <- holdDyn [] (fromMaybe [] <$> customersE)

  elClass "div" "kpis" $ do
    kpi "Clientes" (tshow . length <$> customersDyn)
    kpi "Con cuenta Google" (tshow . length . filter csHasAccount <$> customersDyn)

  selectE <- el "table" $ do
    el "thead" $ el "tr" $
      forM_ ["Cliente", "Email", "Teléfono", "Pedidos", "Total cobrado", "Último pedido", "", ""] (el "th" . text)
    el "tbody" $ switchHold never =<< dyn (ffor customersDyn $ \cs ->
      if null cs
        then never <$ el "tr" (elAttr "td" ("colspan" =: "8") $ elClass "span" "muted" $
               text "Aún no hay clientes: aparecerán con su primer pedido.")
        else leftmost <$> mapM customerRow cs)

  selDyn <- holdDyn Nothing (Just <$> selectE)
  dyn_ $ ffor selDyn $ \case
    Nothing -> elClass "p" "muted" $ text "Selecciona un cliente para ver su historial de compras."
    Just c -> do
      elClass "h2" "h2" $ text ("Historial de " <> csName c <> " (" <> csEmail c <> ")")
      pb2 <- getPostBuild
      histE <- getAndDecode (("/api/admin/customers/" <> csEmail c <> "/orders") <$ pb2)
      histDyn <- holdDyn [] (fromMaybe [] <$> histE)
      void (ordersBoard histDyn "Sin pedidos registrados.")

customerRow :: MonadWidget t m => CustomerSummary -> m (Event t CustomerSummary)
customerRow c = el "tr" $ do
  el "td" $ el "strong" $ text (csName c)
  el "td" $ text (csEmail c)
  elClass "td" "mono" $ text (if T.null (csPhone c) then "—" else csPhone c)
  elClass "td" "mono" $ text (tshow (csOrderCount c))
  elClass "td" "mono" $ text (mxn (csTotalSpentCents c))
  el "td" $ text (fmtDay (csLastOrderAt c))
  el "td" $ if csHasAccount c then elClass "span" "badge paid" (text "Cuenta") else blank
  el "td" $ do
    (btn, _) <- elAttr' "button" ("class" =: "pill") $ text "Historial"
    pure (c <$ domEvent Click btn)

-- ── mensajes ────────────────────────────────────────────────────────────

mensajesTab :: MonadWidget t m => m ()
mensajesTab = do
  pb <- getPostBuild
  rec
    msgsE <- getAndDecode (("/api/admin/messages" :: Text) <$ leftmost [() <$ pb, () <$ readRespE])
    msgsDyn <- holdDyn [] (fromMaybe [] <$> msgsE)

    elClass "div" "kpis" $ do
      kpi "Mensajes" (tshow . length <$> msgsDyn)
      kpi "Sin leer" (tshow . length . filter (isNothing . cmReadAt) <$> msgsDyn)

    elClass "h2" "h2" $ text "Mensajes del formulario de contacto"
    readE <- el "table" $ do
      el "thead" $ el "tr" $
        forM_ ["Fecha", "Nombre", "Contacto", "Mensaje", "Estado", ""] (el "th" . text)
      el "tbody" $ switchHold never =<< dyn (ffor msgsDyn $ \ms ->
        if null ms
          then never <$ el "tr" (elAttr "td" ("colspan" =: "6") $ elClass "span" "muted" $ text "Sin mensajes todavía.")
          else leftmost <$> mapM messageRow ms)

    readRespE <- performRequestAsync $
      (\mid -> postEmptyXhr ("/api/admin/messages/" <> tshow mid <> "/read")) <$> readE
  pure ()

messageRow :: MonadWidget t m => ContactMessage -> m (Event t Int64)
messageRow m = el "tr" $ do
  el "td" $ text (fmtTime (cmCreatedAt m))
  el "td" $ el "strong" $ text (cmName m)
  el "td" $ do
    text (cmEmail m)
    el "br" blank
    elClass "span" "mono" $ text (cmPhone m)
  el "td" $ text (cmMessage m)
  el "td" $ case cmReadAt m of
    Nothing -> elClass "span" "badge pending_payment" $ text "Nuevo"
    Just _  -> elClass "span" "badge completed" $ text "Leído"
  el "td" $ case cmReadAt m of
    Nothing -> do
      (btn, _) <- elAttr' "button" ("class" =: "pill") $ text "Marcar leído"
      pure (cmId m <$ domEvent Click btn)
    Just _  -> pure never
