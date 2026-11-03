import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tiny key-value store. Reads are synchronous because the data is
/// loaded before the app starts. This is the seam where Drift will
/// replace shared_preferences later.
abstract class LocalStore {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// Used by tests and as the default when nothing else is provided.
class MemoryStore implements LocalStore {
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
}

class SharedPrefsStore implements LocalStore {
  SharedPrefsStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) {
    try {
      return _prefs.getString(key);
    } catch (e) {
      debugPrint('LocalStore read failed for $key: $e');
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _prefs.setString(key, value);
    } catch (e) {
      // Logged only for now. A visible sync/save status comes later.
      debugPrint('LocalStore write failed for $key: $e');
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      await _prefs.remove(key);
    } catch (e) {
      debugPrint('LocalStore remove failed for $key: $e');
    }
  }
}

final localStoreProvider = Provider<LocalStore>((ref) => MemoryStore());
