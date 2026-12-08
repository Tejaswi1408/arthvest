import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal async string storage. Repositories depend on this, not on
/// shared_preferences, so tests can run against [InMemoryKeyValueStore].
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);
}

class InMemoryKeyValueStore implements KeyValueStore {
  InMemoryKeyValueStore([Map<String, String>? initial])
    : values = {...?initial};

  final Map<String, String> values;

  /// When true, writes throw: used to test failure handling.
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('simulated storage failure');
    values[key] = value;
  }
}

/// One JSON document under a single key.
///
/// Writes are serialized: a save never overtakes an earlier one, so the last
/// state handed to [save] is always the one left on disk even when mutations
/// arrive faster than storage completes.
class JsonDocument {
  JsonDocument(this._store, this.key);

  final KeyValueStore _store;
  final String key;
  Future<void>? _lastWrite;

  /// The stored JSON, or null when nothing is stored or it cannot be decoded
  /// (a corrupt document is reported and treated as absent rather than
  /// crashing the app on launch).
  Future<Object?> load() async {
    final raw = await _store.read(key);
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } on FormatException catch (e) {
      debugPrint('Ignoring corrupt "$key" document: $e');
      return null;
    }
  }

  Future<void> save(Object json) {
    final encoded = jsonEncode(json);
    final previous = _lastWrite;
    final write = previous == null
        ? _store.write(key, encoded)
        : previous
              .catchError((Object _) {})
              .then((_) => _store.write(key, encoded));
    _lastWrite = write;
    return write;
  }
}
