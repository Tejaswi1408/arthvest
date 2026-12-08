import 'package:flutter/foundation.dart';

import '../core/stocks.dart';

/// A named, ordered list of unique symbols.
@immutable
class Watchlist {
  Watchlist({
    required this.id,
    required this.name,
    List<String> symbols = const [],
  }) : symbols = List.unmodifiable(symbols);

  final String id;
  final String name;
  final List<String> symbols;

  bool get isEmpty => symbols.isEmpty;

  Watchlist copyWith({String? name, List<String>? symbols}) => Watchlist(
    id: id,
    name: name ?? this.name,
    symbols: symbols ?? this.symbols,
  );

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'symbols': symbols};

  /// Lenient decoding: unknown or duplicate symbols (e.g. from an older app
  /// version) are dropped instead of failing the whole document.
  static Watchlist? tryFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final name = json['name'];
    final rawSymbols = json['symbols'];
    if (id is! String || name is! String || rawSymbols is! List<Object?>) {
      return null;
    }
    final symbols = <String>[];
    for (final s in rawSymbols) {
      if (s is String && StockCatalog.contains(s) && !symbols.contains(s)) {
        symbols.add(s);
      }
    }
    return Watchlist(id: id, name: name, symbols: symbols);
  }
}
