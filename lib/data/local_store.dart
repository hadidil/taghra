import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny key-value store. Reads are synchronous because the data is
/// loaded before the app starts. This is the seam where Drift will
/// replace shared_preferences later.
abstract class LocalStore {
  final Set<String> corruptKeys = {};
  final ValueNotifier<int> recoveryChanges = ValueNotifier(0);

  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
  Future<void> writeBatch(Map<String, String?> changes);
  Future<void> recover() async {}
  bool get recoveryRequired => corruptKeys.isNotEmpty;
  bool get recoveredPendingWrite => false;

  /// Retain original bytes and prevent a partial decoder overwriting them.
  void reportCorruption(String key) {
    if (corruptKeys.add(key)) {
      scheduleMicrotask(() => recoveryChanges.value++);
    }
  }

  void ensureWritable(Iterable<String> keys) {
    if (keys.any(corruptKeys.contains)) throw const StorageFailure();
  }
}

class StorageFailure implements Exception {
  const StorageFailure();
  @override
  String toString() =>
      'Could not save on this device. Your original data is retained.';
}

/// Used by tests and as the default when nothing else is provided.
class MemoryStore extends LocalStore {
  final _data = <String, String>{};

  @override
  String? read(String key) => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }

  @override
  Future<void> writeBatch(Map<String, String?> changes) async {
    ensureWritable(changes.keys);
    for (final entry in changes.entries) {
      if (entry.value == null) {
        _data.remove(entry.key);
      } else {
        _data[entry.key] = entry.value!;
      }
    }
  }
}

class SharedPrefsStore extends LocalStore {
  SharedPrefsStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) {
    return _prefs.getString(key);
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      if (!await _prefs.setString(key, value)) throw const StorageFailure();
    } catch (_) {
      // The plugin updates its memory cache before persistence completes.
      await _prefs.reload();
      throw const StorageFailure();
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      if (!await _prefs.remove(key)) throw const StorageFailure();
    } catch (_) {
      await _prefs.reload();
      throw const StorageFailure();
    }
  }

  @override
  Future<void> writeBatch(Map<String, String?> changes) =>
      throw UnsupportedError(
        'Use JournaledStore for application transactions.',
      );
}

final localStoreProvider = Provider<LocalStore>((ref) => MemoryStore());
