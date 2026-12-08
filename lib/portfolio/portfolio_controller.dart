import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../core/stocks.dart';
import '../market/quote_store.dart';
import '../storage/key_value_store.dart';
import 'models.dart';
import 'order_validation.dart';

sealed class OrderResult {
  const OrderResult();
}

final class OrderFilled extends OrderResult {
  const OrderFilled(this.order, this.balanceAfter);
  final Order order;
  final Money balanceAfter;
}

final class OrderRejected extends OrderResult {
  const OrderRejected(this.message);
  final String message;
}

class PortfolioRepository {
  PortfolioRepository(KeyValueStore store)
    : _doc = JsonDocument(store, 'portfolio.v1');

  final JsonDocument _doc;

  Future<Portfolio?> load() async => Portfolio.tryFromJson(await _doc.load());

  /// Wallet, holdings and orders live in one document so an order is saved
  /// atomically: there is no state where cash moved but the holding did not.
  Future<void> save(Portfolio portfolio) => _doc.save(portfolio.toJson());
}

/// Executes simulated market orders against the wallet and holdings.
class PortfolioController extends ChangeNotifier {
  PortfolioController(
    this._repository,
    this._quotes, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final PortfolioRepository _repository;
  final QuoteStore _quotes;
  final DateTime Function() _clock;

  Portfolio _portfolio = Portfolio.initial();
  bool _busy = false;
  int _orderCounter = 0;

  Portfolio get portfolio => _portfolio;
  bool get isSubmitting => _busy;

  Future<void> load() async {
    try {
      final stored = await _repository.load();
      if (stored != null) _portfolio = stored;
    } catch (e) {
      debugPrint('Could not load portfolio, starting fresh: $e');
    }
    notifyListeners();
  }

  /// Fills a market order at the LTP *at this instant*.
  ///
  /// The order is persisted before it is applied in memory: if saving fails
  /// the order is rejected and the wallet is untouched.
  Future<OrderResult> placeMarketOrder({
    required String symbol,
    required OrderSide side,
    required int quantity,
  }) async {
    if (_busy) return const OrderRejected('Another order is still processing');
    if (!StockCatalog.contains(symbol)) {
      return OrderRejected('Unknown stock $symbol');
    }
    final parsed = OrderValidation.parseQuantity('$quantity');
    if (parsed.error != null) return OrderRejected(parsed.error!);

    final price = _quotes.latest(symbol).ltp;
    final error = OrderValidation.check(
      portfolio: _portfolio,
      symbol: symbol,
      side: side,
      quantity: quantity,
      price: price,
    );
    if (error != null) return OrderRejected(error);

    final order = Order(
      id: _newOrderId(),
      symbol: symbol,
      side: side,
      quantity: quantity,
      price: price,
      executedAt: _clock(),
    );
    final next = _portfolio.apply(order);

    _setBusy(true);
    try {
      await _repository.save(next);
    } catch (e) {
      debugPrint('Order save failed: $e');
      return const OrderRejected(
        'Could not save the order, so it was not placed. Please try again.',
      );
    } finally {
      _setBusy(false);
    }

    _portfolio = next;
    notifyListeners();
    return OrderFilled(order, next.cash);
  }

  /// Restores the starting balance and clears holdings and history.
  Future<void> reset() async {
    if (_busy) return;
    final fresh = Portfolio.initial();
    await _repository.save(fresh);
    _portfolio = fresh;
    notifyListeners();
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }

  String _newOrderId() {
    final stamp = _clock().millisecondsSinceEpoch
        .toRadixString(36)
        .toUpperCase();
    return 'ORD-$stamp-${_orderCounter++}';
  }
}
