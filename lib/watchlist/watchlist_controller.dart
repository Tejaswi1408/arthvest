import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/stocks.dart';
import 'watchlist.dart';
import 'watchlist_repository.dart';

/// Owns the user's watchlists. Every mutation updates memory immediately (so
/// the UI never waits on disk) and then persists the full state.
class WatchlistController extends ChangeNotifier {
  WatchlistController(this._repository);

  static const int maxNameLength = 24;
  static const String defaultName = 'Favourites';
  static const List<String> defaultSymbols = [
    'RELIANCE',
    'TCS',
    'INFY',
    'HDFCBANK',
  ];

  final WatchlistRepository _repository;
  List<Watchlist> _watchlists = const [];
  String? _selectedId;
  Object? _saveError;
  int _idCounter = 0;

  List<Watchlist> get watchlists => _watchlists;

  Watchlist? get selected {
    for (final w in _watchlists) {
      if (w.id == _selectedId) return w;
    }
    return _watchlists.isEmpty ? null : _watchlists.first;
  }

  /// Set when the last save failed; cleared by the next successful save.
  Object? get saveError => _saveError;

  Future<void> load() async {
    WatchlistSnapshot? snapshot;
    try {
      snapshot = await _repository.load();
    } catch (e) {
      debugPrint('Could not load watchlists: $e');
    }
    if (snapshot == null) {
      // First launch: start with something useful on screen.
      _watchlists = [
        Watchlist(id: _newId(), name: defaultName, symbols: defaultSymbols),
      ];
      _selectedId = _watchlists.first.id;
      _commit();
      return;
    }
    _watchlists = snapshot.watchlists;
    _selectedId = snapshot.selectedId;
    notifyListeners();
  }

  void select(String id) {
    if (_selectedId == id || _indexOf(id) < 0) return;
    _selectedId = id;
    _commit();
  }

  /// Returns an error message, or null when [name] is acceptable.
  String? validateName(String name, {String? excludingId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Name cannot be empty';
    if (trimmed.length > maxNameLength) {
      return 'Keep it under $maxNameLength characters';
    }
    final clash = _watchlists.any(
      (w) =>
          w.id != excludingId && w.name.toLowerCase() == trimmed.toLowerCase(),
    );
    return clash ? 'A watchlist with this name already exists' : null;
  }

  /// Creates and selects a new watchlist. Returns its id.
  String create(String name) {
    final error = validateName(name);
    if (error != null) throw ArgumentError(error);
    final list = Watchlist(id: _newId(), name: name.trim());
    _watchlists = [..._watchlists, list];
    _selectedId = list.id;
    _commit();
    return list.id;
  }

  void rename(String id, String name) {
    final error = validateName(name, excludingId: id);
    if (error != null) throw ArgumentError(error);
    _update(id, (w) => w.copyWith(name: name.trim()));
  }

  void delete(String id) {
    final index = _indexOf(id);
    if (index < 0) return;
    _watchlists = [..._watchlists]..removeAt(index);
    if (_selectedId == id) {
      _selectedId = _watchlists.isEmpty
          ? null
          : _watchlists[index.clamp(0, _watchlists.length - 1)].id;
    }
    _commit();
  }

  /// Replaces the stocks in the list with [symbols], keeping the existing
  /// order for stocks that stay and appending new ones at the end.
  void setSymbols(String id, Set<String> symbols) {
    _update(id, (w) {
      final kept = w.symbols.where(symbols.contains);
      final added = StockCatalog.symbols.where(
        (s) => symbols.contains(s) && !w.symbols.contains(s),
      );
      return w.copyWith(symbols: [...kept, ...added]);
    });
  }

  void removeSymbol(String id, String symbol) {
    _update(id, (w) => w.copyWith(symbols: [...w.symbols]..remove(symbol)));
  }

  /// Re-inserts [symbol] at [index] (used to undo a removal).
  void insertSymbol(String id, String symbol, int index) {
    if (!StockCatalog.contains(symbol)) return;
    _update(id, (w) {
      if (w.symbols.contains(symbol)) return w;
      final symbols = [...w.symbols]
        ..insert(index.clamp(0, w.symbols.length), symbol);
      return w.copyWith(symbols: symbols);
    });
  }

  /// Moves the stock at [from] so it ends up at index [to].
  void move(String id, int from, int to) {
    _update(id, (w) {
      if (from < 0 || from >= w.symbols.length) return w;
      final symbols = [...w.symbols];
      final symbol = symbols.removeAt(from);
      symbols.insert(to.clamp(0, symbols.length), symbol);
      return w.copyWith(symbols: symbols);
    });
  }

  void _update(String id, Watchlist Function(Watchlist) change) {
    final index = _indexOf(id);
    if (index < 0) return;
    final updated = change(_watchlists[index]);
    if (identical(updated, _watchlists[index])) return;
    _watchlists = [..._watchlists]..[index] = updated;
    _commit();
  }

  int _indexOf(String id) => _watchlists.indexWhere((w) => w.id == id);

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_idCounter++}';

  void _commit() {
    notifyListeners();
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      await _repository.save(
        WatchlistSnapshot(watchlists: _watchlists, selectedId: selected?.id),
      );
      if (_saveError != null) {
        _saveError = null;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Could not save watchlists: $e');
      _saveError = e;
      notifyListeners();
    }
  }
}
