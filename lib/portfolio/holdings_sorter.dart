import 'package:flutter/foundation.dart';

import '../market/quote_store.dart';
import 'models.dart';
import 'portfolio_controller.dart';

enum HoldingSortField {
  pnl('P&L'),
  symbol('Symbol'),
  value('Value');

  const HoldingSortField(this.label);
  final String label;
}

/// Keeps the display order of holdings correct as prices move.
///
/// Re-sorts once per tick batch, but notifies only when the *order* actually
/// changes, so in the common case a tick rebuilds individual row cells and
/// never the list itself. When a row crosses another (e.g. loss → gain under
/// P&L sort) the list rebuilds and the keyed rows move.
class HoldingsSorter extends ChangeNotifier {
  HoldingsSorter(this._portfolio, this._quotes) {
    _portfolio.addListener(_onPortfolioChanged);
    _quotes.batches.addListener(_resort);
    _resort(force: true);
  }

  final PortfolioController _portfolio;
  final QuoteStore _quotes;

  HoldingSortField _field = HoldingSortField.pnl;
  bool _descending = true;
  List<Holding> _order = const [];

  HoldingSortField get field => _field;
  bool get descending => _descending;

  /// Holdings in display order.
  List<Holding> get order => _order;

  /// Selecting the active field flips direction; a new field starts at its
  /// natural direction (A→Z for symbol, high→low for numbers).
  void sortBy(HoldingSortField field) {
    if (field == _field) {
      _descending = !_descending;
    } else {
      _field = field;
      _descending = field != HoldingSortField.symbol;
    }
    _resort(force: true);
  }

  void _onPortfolioChanged() => _resort(force: true);

  void _resort({bool force = false}) {
    final holdings = _portfolio.portfolio.holdings.values.toList();
    int key(Holding a, Holding b) => switch (_field) {
      HoldingSortField.symbol => a.symbol.compareTo(b.symbol),
      HoldingSortField.pnl => _pnl(a).compareTo(_pnl(b)),
      HoldingSortField.value => _value(a).compareTo(_value(b)),
    };
    holdings.sort((a, b) {
      final primary = _descending ? key(b, a) : key(a, b);
      // Stable tie-break so equal rows don't swap back and forth on ticks.
      return primary != 0 ? primary : a.symbol.compareTo(b.symbol);
    });

    if (!force && _sameOrder(holdings)) return;
    _order = List.unmodifiable(holdings);
    notifyListeners();
  }

  bool _sameOrder(List<Holding> next) {
    if (next.length != _order.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (!identical(next[i], _order[i])) return false;
    }
    return true;
  }

  int _pnl(Holding h) => h.pnl(_quotes.latest(h.symbol).ltp).paise;
  int _value(Holding h) => h.currentValue(_quotes.latest(h.symbol).ltp).paise;

  @override
  void dispose() {
    _portfolio.removeListener(_onPortfolioChanged);
    _quotes.batches.removeListener(_resort);
    super.dispose();
  }
}
