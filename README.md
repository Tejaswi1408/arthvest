# Arthvest

A simulated trading app for NSE stocks, built with Flutter. It runs entirely on
the device. A mock market feed streams live prices for 10 stocks, and the app
lets you keep watchlists, place simulated market orders against a wallet, and
track holdings with live P&L.

| Tab | What it does |
| --- | --- |
| **Watchlist** | Multiple watchlists (create / rename / delete), stock picker, drag to reorder, swipe or menu to remove (with undo), live LTP / change / change %, tap a row to trade |
| **Markets** | All 10 stocks with live LTP, change and change %, a green or red flash on every tick, an advances/declines bar, and feed settings (tick rate, pause) |
| **Holdings** | Live P&L per row, summary card (invested, current value, total P&L ₹ and %, cash), sort by P&L / symbol / value, tap a row to trade |
| **Orders** | Order history (newest first), wallet balance, account reset |

The Buy/Sell ticket opens from any row. It shows the LTP, order value, maximum
affordable quantity and the funds or holdings check, and all of them update on
every tick. Validation errors appear inline. Submitting executes at the LTP at
that moment and opens a confirmation screen.

## Run it

Requires Flutter **stable** (developed on 3.47 / Dart 3.13).

```bash
flutter pub get
flutter run
```

No backend, keys or other setup are needed. Watchlists, wallet balance,
holdings and order history persist across restarts in `shared_preferences`.
The app starts with **₹10,00,000** in the wallet.

Tests:

```bash
flutter test      # 40 tests: unit (money, feed, watchlists, orders) + widget flows
flutter analyze
```

> **Windows desktop:** Flutter needs Windows **Developer Mode** (symlink
> support) to build plugins. Android, iOS, web (`flutter run -d chrome`),
> macOS and Linux need nothing extra.

### Tick rate

The default is 2 ticks/s per stock (20/s overall). You can change it:

* **at runtime:** Markets → ⚙ (tune icon) → slider from 0.5 to **50 ticks/s per
  stock (500/s overall)**. The sheet also shows the measured rate and a
  pause/resume switch.
* **at build time:** `flutter run --dart-define=TICKS_PER_SEC=10`

## Architecture

```
lib/
  core/        Money (int paise), Percent (int basis points), stock catalog
  market/      Quote, QuoteStore (single price source), MockMarketFeed, price model
    ui/        Markets screen, feed settings sheet
  watchlist/   Watchlist model, repository, controller
    ui/        Watchlist screen, picker and name dialogs
  portfolio/   Order / Holding / Portfolio models, validation, controller, sorter
    ui/        Holdings and Orders screens
  trading/     Buy/Sell ticket and confirmation screens
  storage/     KeyValueStore abstraction + serialized JSON documents
  ui/          Theme, navigation, shared widgets (LiveQuote, TickFlash, QuoteTile)
  app.dart     Providers, app shell, feed lifecycle
  main.dart    Bootstrap: load persisted state, start feed, runApp
```

Each feature folder has a plain-Dart domain layer (models, controller,
repository) and a `ui/` folder on top of it. State management uses
`provider` with `ChangeNotifier` and `ValueListenable`. Dependencies are
created once in `main.dart` and injected, so tests can use in-memory storage
and drive prices by hand.

### Market data: one source, fine-grained updates

* **`QuoteStore` is the only source of prices.** Every screen reads from it.
  Each symbol has its own `ValueNotifier<Quote>`, so a tick for INFY rebuilds
  only widgets bound to INFY. Aggregates such as the portfolio totals, P&L
  sorting and market breadth listen to `batches`, which fires **once per
  published batch** rather than once per symbol.
* **`MockMarketFeed` separates generating ticks from delivering them.** Ticks
  are generated at the configured rate (a random stock per tick, using a
  mean-reverting random walk snapped to the ₹0.05 tick size and kept within a
  ±10% circuit band). They are delivered in batches on a ~60 Hz clock. Several
  ticks for one stock within a batch are merged into the latest one. So at
  50 ticks/s per stock the UI still does **at most one rebuild per row per
  frame**, and UI cost depends on the frame rate rather than the tick rate.
* **No catch-up bursts.** If the clock stalls (app in the background, a
  debugger break, a long frame), at most 250 ms of ticks are generated. The
  feed stops when the app is hidden and resumes from the latest prices.
* **Flash direction** is computed against the price that was on screen, not
  against an intermediate tick the user never saw.
* `MarketFeed` is an interface, so a WebSocket feed could replace the mock
  without changes to any screen.

### Correct row binding

Rows bind to prices **by symbol, never by list index**: `LiveQuote(symbol)`
wraps a `ValueListenableBuilder` on that symbol's notifier. As a result:

* After a reorder, each row still shows its own stock's price (rows are keyed
  by symbol, and the subscription moves with the row).
* A removed row drops its listener when it is disposed, so it stops receiving
  ticks.
* Two watchlists that contain the same stock read the same notifier and show
  identical prices.
* Only the visible tab is mounted. Returning to a tab rebuilds it from the
  current quotes, so it never shows a stale snapshot.

Each price cell sits in a `RepaintBoundary`, and `TickFlash` runs one short
animation per cell. Numbers use tabular figures so columns don't jitter as
digits change.

### Money and decimals

* All money is **`int` paise** (`Money`), and percentages are **`int` basis
  points** (`Percent`). No `double` is used in money calculations, so
  `qty × LTP`, wallet debits and sums are exact. There is a test for
  `0.1 + 0.2 == 0.3`.
* A holding stores its exact **total cost basis**, not an average price. The
  average cost is derived (rounded half away from zero) for display only, so
  repeated buys never accumulate rounding error.
* A partial sell keeps a proportional share of the cost basis for the
  remaining shares. The average cost stays the same.
* The holdings summary uses the same quote snapshot as the rows, and all
  values are exact integers. Total P&L therefore always equals the sum of the
  row P&Ls.
* The random walk uses doubles internally, but its output is always rounded
  to whole paise before it becomes a price.

### Orders, validation, persistence

* `OrderValidation` holds pure rules that both the form (inline errors) and the
  controller (final check at submit) use:
  * Quantity text is **validated, not filtered**, so `-5`, `0`, `2.5` and
    `abc` each get a specific message.
  * Buys are checked against the wallet balance.
  * Sells are checked against the quantity held.
* `placeMarketOrder` reads the LTP **at the moment of submission**,
  re-validates, and then **saves before applying the order in memory**. If the
  save fails, the order is rejected and the wallet is untouched. A busy flag
  prevents double submits.
* Wallet, holdings and orders are stored in **one JSON document**, so each
  order is saved atomically. Watchlists are stored in a separate document.
* `JsonDocument` serializes writes so the newest state is always the one left
  in storage. Corrupt or unknown stored data is ignored with a log message
  instead of crashing the app (unknown symbols are dropped, missing fields
  fall back to defaults).
* Watchlist save failures show a snackbar. Changes are kept in memory.

### Holdings sorting

`HoldingsSorter` re-sorts once per tick batch and **notifies only when the
order actually changes**. Most ticks therefore update individual cells without
rebuilding the list. When one row's P&L moves past another's (for example
from loss to gain), the list rebuilds and the keyed rows move. Ties are broken
by symbol so that equal rows don't swap back and forth. Tapping the active
sort chip reverses the direction. The default sort is P&L, highest first.

## Tests

| Area | Covered |
| --- | --- |
| `test/core` | Indian grouping, exact parsing, no drift, rounding, percentages |
| `test/market` | Tick rate accuracy, one batch per step, merging under 500 ticks/s, catch-up cap, flash direction, ±10% band and tick size |
| `test/watchlist` | Restart restores lists/order/removals, delete-all persists, name rules, save failure surfaced, corrupt/unknown data |
| `test/portfolio` | Fill at submit LTP, exact debit, weighted average, partial/full sell, insufficient funds, oversell, invalid qty, restart, failed save leaves wallet untouched, totals equal the sum of rows |
| `test/widget` | Rows update in place, pre-filled ticket, reorder binding, empty states, live order value + inline errors + blocked submit, buy → holdings, P&L re-sort when rows cross, sell to zero removes row |

## Trade-offs

* Prices are not saved across restarts. Each session's feed starts from the
  reference prices, which serve as the previous close.
* Only market orders are supported (no limit orders, brokerage or taxes),
  and selling does not record realised P&L.
* The `ReorderableListView` and the tab-per-screen shell were chosen for
  simplicity. Scroll position isn't kept when you switch tabs.
