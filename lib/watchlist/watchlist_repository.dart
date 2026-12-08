import '../storage/key_value_store.dart';
import 'watchlist.dart';

/// Persisted watchlist state.
class WatchlistSnapshot {
  const WatchlistSnapshot({required this.watchlists, this.selectedId});

  final List<Watchlist> watchlists;
  final String? selectedId;
}

class WatchlistRepository {
  WatchlistRepository(KeyValueStore store)
    : _doc = JsonDocument(store, 'watchlists.v1');

  final JsonDocument _doc;

  /// Null on first launch (or if the stored document is unreadable).
  Future<WatchlistSnapshot?> load() async {
    final json = await _doc.load();
    if (json is! Map<String, Object?>) return null;
    final rawLists = json['watchlists'];
    if (rawLists is! List<Object?>) return null;
    final selected = json['selectedId'];
    return WatchlistSnapshot(
      watchlists: [
        for (final raw in rawLists) ?Watchlist.tryFromJson(raw),
      ],
      selectedId: selected is String ? selected : null,
    );
  }

  Future<void> save(WatchlistSnapshot snapshot) => _doc.save({
    'selectedId': snapshot.selectedId,
    'watchlists': [for (final w in snapshot.watchlists) w.toJson()],
  });
}
