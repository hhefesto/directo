# directo's pages in Bend

The Reflex-DOM pages (`frontend/client`, the storefront; `frontend/admin`,
the admin) as bend-frp apps (`~/src/bend-frp`: FRP after Conal Elliott).

## What they mean

Each page is its state and its view. The state is a fold of the page's
inputs (clicks, typing, the answers to its requests, the location's hash),
one step per input (`cl.update` in `Client.bend`, `ad.update` in
`Admin.bend`), as each Reflex Dynamic is the fold of its events; the view
is a function of the state (`ClientView.bend`, `AdminView.bend`). So what
a page shows after some inputs is the view of the fold of those inputs:
the same inputs, the same page.

- **The storefront** (`Client*.bend`, `client.html`): client/Main.hs's
  views by the location's hash (read once at the start, written on each
  navigation), the products, the signed-in customer, the payment
  providers, the cart (kept in localStorage, read at the start and written
  on each change, emptied when the hash says a payment went through), the
  forms and their requests.
- **The admin** (`Admin*.bend`, `admin.html`): admin/Main.hs's workflow
  (loading, the login, the panel, built afresh on each sign-in) and its
  five tabs (Dashboard, Pedidos, Productos, Clientes, Mensajes), each list
  as last read, read again after a change; printing the guía and copying
  its text through the page's host (`window.print`, the clipboard).
- What both share (`Common.bend`): requests and what their answers read
  as, the request bodies' JSON (the API's types, `shared/Types.bend`), the
  formats of money and times.
- The state's records (`ClientState.bend`, `AdminState.bend`) are written
  by `ClientGen.bend` and `AdminGen.bend` through `Gen.bend` (Bend has no
  record update): `bend ClientGen.bend > ClientState.bend`.

Where Reflex keeps every view mounted and hides the others, these build
only the one shown.

## Built

    web/build.sh OUT        # OUT/index.html (the storefront), OUT/admin/index.html

`bend PAGE.html -o DIR` bundles each page (its Bend compiled to
JavaScript, with bend-frp's runtime); build.sh then puts the stylesheets in
its head (`/static/...`, served beside the pages, as the Reflex pages have
them). The flake builds it as `.#directo-pages`, and `.#website` is the
pages with `frontend/static`: the NixOS module's default static root (the
storefront at `/`, the admin at `/admin/`). The Reflex site stays as
`.#website-reflex`.

## Checked

`web/test/pages.sh BACKEND_BIN [REFLEX_SITE [HS_BUNDLE]]` serves both
sites from one nginx (`/reflex/`, `/bend/`, `/static/`, `/api/` to the
backend, as the module's nginx does), on a throwaway PostgreSQL with the
real migrations, and `compare.html` (driven by `drive.mjs` in headless
Chrome) opens each case in both pages, does the same clicks and typing in
both and compares what they show: the elements (tags, attributes,
children in order), the texts, the inputs' values and checked boxes.

**63 cases, 63 same, 0 differ** (2026-11-22): 40 of the storefront (each
view by its hash: inicio, tienda, a product and an unknown one, contacto,
the cart empty, kept and unreadable, cuenta, the payment pages, unknown
hashes, the seven category pages; navigating by a category pill, the
search, a card; the cart filled from the cards and from a product, its
rows, to the checkout and not when empty; the checkout's fields and an
order placed; the contact form refused and sent; the header and footer)
and 23 of the admin (the login screen, a wrong password, the login; the
dashboard and an order's detail; pedidos and its filters; marking paid, a
paid order's guía, shipping without a waybill and with one, completing;
productos, editing, a save refused (a SKU taken) and a save; clientes;
historial and an order; mensajes; signing out). A Google sign-in is not
made (it would ask Google). That run had the Bend backend of
`.#directo-backend-bundle` behind both pages, on a database migrated by
the Bend directo-migrate of the same bundle.

The flake's pages are the same as build.sh's from this checkout: their
JavaScript and index pages are byte for byte the same but for the chunks'
names (a hash of where they were built).

`bend FILE --check-only` prints ALL PROOFS CHECK on every module here
(the flake's `modules` check).

`probe/Search.bend`: the store's search on a catalog as the backend
answers it, how many products each search keeps.

## Outside Bend

The page test's eyes are JavaScript (`compare.js`, `drive.mjs`), since
they drive a browser's DOM; the pages themselves are Bend, with
bend-frp's runtime (`runtime.js`) and the few lines in each PAGE.html that
mount the app and give it its host (the hash, leaving for a provider's
page; printing, the clipboard).
