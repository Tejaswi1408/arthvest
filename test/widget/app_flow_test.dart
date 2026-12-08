import 'package:arthvest/app.dart';
import 'package:arthvest/core/money.dart';
import 'package:arthvest/market/market_feed.dart';
import 'package:arthvest/market/quote_store.dart';
import 'package:arthvest/portfolio/models.dart';
import 'package:arthvest/portfolio/portfolio_controller.dart';
import 'package:arthvest/storage/key_value_store.dart';
import 'package:arthvest/trading/order_ticket_screen.dart';
import 'package:arthvest/watchlist/watchlist_controller.dart';
import 'package:arthvest/watchlist/watchlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Harness {
  _Harness(this.storage) : quotes = QuoteStore.fromCatalog() {
    feed = MockMarketFeed(store: quotes); // never started: tests drive prices
    watchlists = WatchlistController(WatchlistRepository(storage));
    portfolio = PortfolioController(PortfolioRepository(storage), quotes);
  }

  final InMemoryKeyValueStore storage;
  final QuoteStore quotes;
  late final MockMarketFeed feed;
  late final WatchlistController watchlists;
  late final PortfolioController portfolio;

  void setPrice(String symbol, String rupees) =>
      quotes.publish([quotes.latest(symbol).tick(Money.tryParse(rupees)!)]);

  Future<void> pump(WidgetTester tester) async {
    await watchlists.load();
    await portfolio.load();
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await tester.pumpWidget(
      ArthvestApp(
        deps: AppDependencies(
          quotes: quotes,
          feed: feed,
          watchlists: watchlists,
          portfolio: portfolio,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Finder _rowText(String symbol, String text) => find.descendant(
  of: find
      .ancestor(of: find.text(symbol), matching: find.byType(InkWell))
      .first,
  matching: find.text(text),
);

void main() {
  late _Harness h;
  setUp(() => h = _Harness(InMemoryKeyValueStore()));

  testWidgets('watchlist rows update in place and open a pre-filled ticket', (
    tester,
  ) async {
    await h.pump(tester);
    expect(find.text('RELIANCE'), findsOneWidget);

    h.setPrice('RELIANCE', '1300.00');
    await tester.pump();
    expect(_rowText('RELIANCE', '1,300.00'), findsOneWidget);

    await tester.tap(find.text('RELIANCE'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderTicketScreen), findsOneWidget);
    expect(find.text('Buy RELIANCE'), findsOneWidget);
  });

  testWidgets('after reorder each row still shows its own stock price', (
    tester,
  ) async {
    await h.pump(tester);
    final id = h.watchlists.selected!.id;
    h.watchlists.move(id, 0, 3); // TCS, INFY, HDFCBANK, RELIANCE
    await tester.pumpAndSettle();

    h.setPrice('RELIANCE', '1111.10');
    h.setPrice('TCS', '3333.30');
    await tester.pump();

    expect(_rowText('RELIANCE', '1,111.10'), findsOneWidget);
    expect(_rowText('TCS', '3,333.30'), findsOneWidget);
    expect(_rowText('INFY', '1,111.10'), findsNothing);
  });

  testWidgets('empty watchlist shows an empty state', (tester) async {
    await h.pump(tester);
    h.watchlists.create('Empty one');
    await tester.pumpAndSettle();
    expect(find.text('Empty one is empty'), findsOneWidget);
    expect(find.text('Add stocks'), findsOneWidget);
  });

  testWidgets(
    'ticket: live LTP/value, inline validation, buy lands in holdings',
    (tester) async {
      await h.pump(tester);
      await tester.tap(find.text('TCS'));
      await tester.pumpAndSettle();

      // Fractional and zero quantities are rejected inline.
      await tester.enterText(find.byType(TextField), '2.5');
      await tester.pump();
      expect(
        find.text('Quantity must be a whole number of shares'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      expect(find.text('Quantity must be at least 1'), findsOneWidget);

      // Order value tracks the live price.
      await tester.enterText(find.byType(TextField), '10');
      h.setPrice('TCS', '3400.00');
      await tester.pump();
      expect(find.text('₹34,000.00'), findsOneWidget);
      h.setPrice('TCS', '3400.05');
      await tester.pump();
      expect(find.text('₹34,000.50'), findsOneWidget);

      // More than the balance: blocked with a clear error.
      await tester.enterText(find.byType(TextField), '1000');
      await tester.pump();
      expect(find.textContaining('Insufficient balance'), findsOneWidget);
      final submit = find.byType(FilledButton);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      // Valid buy executes at LTP at submit.
      await tester.enterText(find.byType(TextField), '10');
      await tester.pump();
      h.setPrice('TCS', '3410.00');
      await tester.pump();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Buy order executed'), findsOneWidget);
      expect(
        h.portfolio.portfolio.cash,
        Portfolio.startingCash - const Money.rupees(34100),
      );

      await tester.tap(find.text('View holdings'));
      await tester.pumpAndSettle();
      expect(find.text('Holdings'), findsWidgets);
      expect(find.text('TCS'), findsOneWidget);
    },
  );

  testWidgets('holdings re-sort by P&L as prices cross; totals match rows', (
    tester,
  ) async {
    h.setPrice('INFY', '1500.00');
    h.setPrice('ITC', '400.00');
    await h.pump(tester);
    await h.portfolio.placeMarketOrder(
      symbol: 'INFY',
      side: OrderSide.buy,
      quantity: 10,
    );
    await h.portfolio.placeMarketOrder(
      symbol: 'ITC',
      side: OrderSide.buy,
      quantity: 10,
    );
    await tester.tap(find.text('Holdings'));
    await tester.pumpAndSettle();

    double y(String s) => tester.getTopLeft(find.text(s)).dy;

    h.setPrice('INFY', '1510.00'); // +100
    h.setPrice('ITC', '395.00'); // -50
    await tester.pump();
    expect(y('INFY'), lessThan(y('ITC')));
    expect(find.text('+₹50.00'), findsOneWidget); // total P&L

    h.setPrice('ITC', '420.00'); // +200, crosses above INFY
    await tester.pump();
    expect(y('ITC'), lessThan(y('INFY')));
    expect(find.text('+₹300.00'), findsOneWidget);

    // Selling everything removes the row.
    await h.portfolio.placeMarketOrder(
      symbol: 'ITC',
      side: OrderSide.sell,
      quantity: 10,
    );
    await tester.pump();
    expect(find.text('ITC'), findsNothing);
  });

  testWidgets('holdings empty state', (tester) async {
    await h.pump(tester);
    await tester.tap(find.text('Holdings'));
    await tester.pumpAndSettle();
    expect(find.text('No holdings yet'), findsOneWidget);
  });
}
