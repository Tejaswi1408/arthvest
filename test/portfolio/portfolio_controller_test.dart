import 'package:arthvest/core/money.dart';
import 'package:arthvest/market/quote.dart';
import 'package:arthvest/market/quote_store.dart';
import 'package:arthvest/portfolio/models.dart';
import 'package:arthvest/portfolio/order_validation.dart';
import 'package:arthvest/portfolio/portfolio_controller.dart';
import 'package:arthvest/storage/key_value_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryKeyValueStore storage;
  late QuoteStore quotes;

  void setPrice(String symbol, String rupees) {
    quotes.publish([quotes.latest(symbol).tick(Money.tryParse(rupees)!)]);
  }

  Future<PortfolioController> launch() async {
    final c = PortfolioController(PortfolioRepository(storage), quotes);
    await c.load();
    return c;
  }

  Future<Order> fill(
    PortfolioController c,
    String symbol,
    OrderSide side,
    int qty,
  ) async {
    final result = await c.placeMarketOrder(
      symbol: symbol,
      side: side,
      quantity: qty,
    );
    expect(
      result,
      isA<OrderFilled>(),
      reason: (result is OrderRejected) ? result.message : null,
    );
    return (result as OrderFilled).order;
  }

  setUp(() {
    storage = InMemoryKeyValueStore();
    quotes = QuoteStore.fromCatalog();
  });

  test(
    'buy executes at LTP at submit, debits exactly and creates a holding',
    () async {
      final c = await launch();
      setPrice('RELIANCE', '1285.45');
      final order = await fill(c, 'RELIANCE', OrderSide.buy, 7);

      expect(order.price, Money.tryParse('1285.45'));
      expect(order.value, Money.tryParse('8998.15'));
      expect(
        c.portfolio.cash,
        Portfolio.startingCash - Money.tryParse('8998.15')!,
      );
      final h = c.portfolio.holdings['RELIANCE']!;
      expect(h.quantity, 7);
      expect(h.averageCost, Money.tryParse('1285.45'));
    },
  );

  test('second buy updates quantity and weighted average cost', () async {
    final c = await launch();
    setPrice('TCS', '3400.00');
    await fill(c, 'TCS', OrderSide.buy, 10);
    setPrice('TCS', '3500.10');
    await fill(c, 'TCS', OrderSide.buy, 5);

    final h = c.portfolio.holdings['TCS']!;
    expect(h.quantity, 15);
    expect(h.costBasis, Money.tryParse('51500.50'));
    // 51500.50 / 15 = 3433.3666… → 3433.37
    expect(h.averageCost, Money.tryParse('3433.37'));
  });

  test(
    'partial sell credits cash, keeps average; full sell removes holding',
    () async {
      final c = await launch();
      setPrice('ITC', '400.00');
      await fill(c, 'ITC', OrderSide.buy, 10);
      setPrice('ITC', '450.00');
      await fill(c, 'ITC', OrderSide.sell, 4);

      expect(c.portfolio.holdings['ITC']!.quantity, 6);
      expect(
        c.portfolio.holdings['ITC']!.averageCost,
        Money.tryParse('400.00'),
      );
      expect(
        c.portfolio.cash,
        Portfolio.startingCash -
            const Money.rupees(4000) +
            const Money.rupees(1800),
      );

      await fill(c, 'ITC', OrderSide.sell, 6);
      expect(c.portfolio.holdings, isNot(contains('ITC')));
      expect(c.portfolio.orders, hasLength(3));
    },
  );

  test('buy beyond balance is rejected and nothing changes', () async {
    final c = await launch();
    setPrice('LT', '3600.00');
    final result = await c.placeMarketOrder(
      symbol: 'LT',
      side: OrderSide.buy,
      quantity: 278,
    );
    expect(result, isA<OrderRejected>());
    expect((result as OrderRejected).message, contains('Insufficient balance'));
    expect(c.portfolio.cash, Portfolio.startingCash);
    expect(c.portfolio.orders, isEmpty);

    // Exactly the whole balance is allowed: 277 × 3600 = 9,97,200.
    await fill(c, 'LT', OrderSide.buy, 277);
  });

  test('selling more than held is rejected', () async {
    final c = await launch();
    await fill(c, 'SBIN', OrderSide.buy, 3);
    final over = await c.placeMarketOrder(
      symbol: 'SBIN',
      side: OrderSide.sell,
      quantity: 4,
    );
    expect(over, isA<OrderRejected>());
    final none = await c.placeMarketOrder(
      symbol: 'INFY',
      side: OrderSide.sell,
      quantity: 1,
    );
    expect((none as OrderRejected).message, contains('do not hold'));
  });

  test('invalid quantities never reach the wallet', () async {
    final c = await launch();
    for (final qty in [0, -5, OrderValidation.maxQuantity + 1]) {
      final r = await c.placeMarketOrder(
        symbol: 'TCS',
        side: OrderSide.buy,
        quantity: qty,
      );
      expect(r, isA<OrderRejected>(), reason: '$qty');
    }
    expect(c.portfolio.cash, Portfolio.startingCash);
  });

  test('wallet, holdings and orders survive restart', () async {
    final c = await launch();
    await fill(c, 'AXISBANK', OrderSide.buy, 12);
    final restarted = await launch();
    expect(restarted.portfolio.cash, c.portfolio.cash);
    expect(
      restarted.portfolio.holdings['AXISBANK']!.costBasis,
      c.portfolio.holdings['AXISBANK']!.costBasis,
    );
    expect(restarted.portfolio.orders.single.id, c.portfolio.orders.single.id);
  });

  test(
    'a failed save rejects the order and leaves the wallet untouched',
    () async {
      final c = await launch();
      storage.failWrites = true;
      final r = await c.placeMarketOrder(
        symbol: 'TCS',
        side: OrderSide.buy,
        quantity: 1,
      );
      expect(r, isA<OrderRejected>());
      expect(c.portfolio.cash, Portfolio.startingCash);
      expect(c.portfolio.holdings, isEmpty);
      expect(c.isSubmitting, isFalse);
    },
  );

  test('aggregate P&L equals the sum of rows', () async {
    final c = await launch();
    for (final s in ['RELIANCE', 'TCS', 'INFY']) {
      await fill(c, s, OrderSide.buy, 3);
    }
    setPrice('RELIANCE', '1300.05');
    setPrice('TCS', '3390.15');
    final rows = c.portfolio.holdings.values.map(
      (h) => h.pnl(quotes.latest(h.symbol).ltp),
    );
    final total = rows.fold(Money.zero, (a, b) => a + b);
    final invested = c.portfolio.holdings.values.fold(
      Money.zero,
      (a, h) => a + h.costBasis,
    );
    final current = c.portfolio.holdings.values.fold(
      Money.zero,
      (a, h) => a + h.currentValue(quotes.latest(h.symbol).ltp),
    );
    expect(current - invested, total);
  });

  group('parseQuantity', () {
    test('accepts whole positive numbers', () {
      expect(OrderValidation.parseQuantity(' 25 ').quantity, 25);
    });
    test('explains each rejection', () {
      expect(OrderValidation.parseQuantity('').error, 'Enter a quantity');
      expect(OrderValidation.parseQuantity('0').error, contains('at least 1'));
      expect(OrderValidation.parseQuantity('-3').error, contains('negative'));
      expect(
        OrderValidation.parseQuantity('2.5').error,
        contains('whole number'),
      );
      expect(OrderValidation.parseQuantity('1e3').error, contains('digits'));
      expect(
        OrderValidation.parseQuantity('99999999999999999999').error,
        contains('Maximum'),
      );
    });
  });

  test('quote tick direction', () {
    final q = quotes.latest('TCS');
    expect(q.tick(q.ltp + const Money(5)).move, PriceMove.up);
    expect(q.tick(q.ltp - const Money(5)).move, PriceMove.down);
  });
}
