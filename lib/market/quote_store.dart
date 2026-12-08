import 'package:flutter/foundation.dart';

import '../core/stocks.dart';
import 'quote.dart';

/// The single source of price data for the whole app.
///
/// Every screen reads prices from here and nowhere else. Each symbol has its
/// own [ValueListenable], so a tick for one stock rebuilds only the widgets
/// bound to that stock. Widgets that need *all* prices at once (portfolio
/// totals, P&L sorting) listen to [batches] instead, which fires once per
/// published batch rather than once per symbol.
class QuoteStore {
  QuoteStore(Iterable<Quote> initial)
    : _quotes = {for (final q in initial) q.symbol: ValueNotifier<Quote>(q)};

  /// Seeds every catalog stock at its reference price.
  factory QuoteStore.fromCatalog() => QuoteStore([
    for (final stock in StockCatalog.all)
      Quote(
        symbol: stock.symbol,
        ltp: stock.referencePrice,
        previousClose: stock.referencePrice,
      ),
  ]);

  final Map<String, ValueNotifier<Quote>> _quotes;
  final _BatchSignal _batches = _BatchSignal();
  bool _disposed = false;

  Iterable<String> get symbols => _quotes.keys;

  /// Live price for [symbol]. Throws [ArgumentError] for unknown symbols.
  ValueListenable<Quote> watch(String symbol) => _notifierFor(symbol);

  /// The current quote for [symbol] at this instant.
  Quote latest(String symbol) => _notifierFor(symbol).value;

  /// Fires once after each [publish], after all per-symbol listeners ran.
  Listenable get batches => _batches;

  /// Applies a batch of ticks atomically from the UI's point of view:
  /// listeners run synchronously here and the framework repaints once on the
  /// next frame, so rows and aggregates never show different generations.
  void publish(Iterable<Quote> updates) {
    if (_disposed) return;
    var changed = false;
    for (final quote in updates) {
      final notifier = _quotes[quote.symbol];
      if (notifier == null) {
        assert(false, 'Tick for unknown symbol ${quote.symbol}');
        continue;
      }
      notifier.value = quote;
      changed = true;
    }
    if (changed) _batches.fire();
  }

  ValueNotifier<Quote> _notifierFor(String symbol) {
    final notifier = _quotes[symbol];
    if (notifier == null) {
      throw ArgumentError.value(symbol, 'symbol', 'no quotes for instrument');
    }
    return notifier;
  }

  void dispose() {
    _disposed = true;
    for (final notifier in _quotes.values) {
      notifier.dispose();
    }
    _batches.dispose();
  }
}

class _BatchSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}
