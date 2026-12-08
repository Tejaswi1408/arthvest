import 'package:flutter/foundation.dart';

import 'money.dart';

/// Static reference data for a tradable instrument.
@immutable
class Stock {
  const Stock(this.symbol, this.name, this.referencePrice);

  final String symbol;
  final String name;

  /// Previous close; the feed starts here and change is measured from it.
  final Money referencePrice;
}

/// The fixed universe of instruments the app supports.
abstract final class StockCatalog {
  static const List<Stock> all = [
    Stock('RELIANCE', 'Reliance Industries', Money(128540)),
    Stock('TCS', 'Tata Consultancy Services', Money(341275)),
    Stock('INFY', 'Infosys', Money(156820)),
    Stock('HDFCBANK', 'HDFC Bank', Money(174260)),
    Stock('ICICIBANK', 'ICICI Bank', Money(131845)),
    Stock('SBIN', 'State Bank of India', Money(81230)),
    Stock('ITC', 'ITC', Money(43215)),
    Stock('LT', 'Larsen & Toubro', Money(362590)),
    Stock('BHARTIARTL', 'Bharti Airtel', Money(168950)),
    Stock('AXISBANK', 'Axis Bank', Money(115485)),
  ];

  static final Map<String, Stock> _bySymbol = {
    for (final stock in all) stock.symbol: stock,
  };

  static List<String> get symbols => [for (final s in all) s.symbol];

  static bool contains(String symbol) => _bySymbol.containsKey(symbol);

  /// Throws [ArgumentError] for an unknown symbol: callers must only pass
  /// symbols that came from this catalog.
  static Stock bySymbol(String symbol) {
    final stock = _bySymbol[symbol];
    if (stock == null) {
      throw ArgumentError.value(symbol, 'symbol', 'unknown instrument');
    }
    return stock;
  }
}
