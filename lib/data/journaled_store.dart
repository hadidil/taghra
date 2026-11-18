import 'dart:convert';

import 'local_store.dart';

const snapshotKey = 'taghra.snapshot.v2';
const journalKey = 'taghra.journal.v2';
const legacyKeys = [
  'taghra.cart.v1',
  'taghra.productPrefs.v1',
  'taghra.categories.v1',
  'taghra.prices.v1',
  'taghra.city.v1',
  'taghra.essentialDecisions.v1',
  'taghra.essentialReview.v1',
  'taghra.profile.v1',
  'taghra.pantry.v1',
  'taghra.activeTrip.v1',
  'taghra.purchases.v1',
  'taghra.customProducts.v1',
  'taghra.manualSelection.v1',
];

/// One logical database document, with an acknowledged redo journal.
/// A prepared journal is an authorized intent and is replayed before editing.
/// Legacy keys are never removed, including unreadable original values.
class JournaledStore extends LocalStore {
  JournaledStore._(this.backend);
  final LocalStore backend;
  Map<String, String> _values = {};
  int _generation = 0;
  bool _ready = false;
  bool _recovered = false;
  Object? startupFailure;
  Future<void> _tail = Future.value();

  static Future<JournaledStore> open(LocalStore backend) async {
    final store = JournaledStore._(backend);
    try {
      await store.recover();
    } catch (error) {
      store.startupFailure = error;
    }
    return store;
  }

  @override
  bool get recoveryRequired => startupFailure != null || super.recoveryRequired;
  @override
  bool get recoveredPendingWrite => _recovered;
  @override
  String? read(String key) => _values[key];

  ({int generation, Map<String, String> values}) _decode(
    String raw,
    String key,
  ) {
    try {
      final json = jsonDecode(raw) as Map;
      final generation = json['generation'] as int;
      if (json['version'] != 2 || generation < 1) throw const FormatException();
      final values = Map<String, String>.from(json['values'] as Map);
      return (generation: generation, values: values);
    } catch (_) {
      reportCorruption(key);
      throw const StorageFailure();
    }
  }

  String _encode(Map<String, String> values, int generation) =>
      jsonEncode({'version': 2, 'generation': generation, 'values': values});

  @override
  Future<void> recover() async {
    // Do not replace an unreadable snapshot/journal with empty state.
    if (corruptKeys.contains(snapshotKey) || corruptKeys.contains(journalKey)) {
      throw const StorageFailure();
    }
    try {
      final raw = backend.read(snapshotKey);
      if (raw != null) {
        final doc = _decode(raw, snapshotKey);
        _values = doc.values;
        _generation = doc.generation;
      } else {
        _values = {};
        for (final key in legacyKeys) {
          final value = backend.read(key);
          if (value != null) _values[key] = value;
        }
        _generation = 0;
      }
      final pending = backend.read(journalKey);
      if (pending != null) {
        final next = _decode(pending, journalKey);
        if (next.generation != _generation + 1 &&
            !(next.generation == _generation && pending == raw)) {
          reportCorruption(journalKey);
          throw const StorageFailure();
        }
        if (next.generation > _generation) {
          await backend.write(snapshotKey, pending);
        }
        _values = next.values;
        _generation = next.generation;
        await backend.remove(journalKey);
        _recovered = true;
      }
      if (_generation == 0) {
        final migrated = _encode(_values, 1);
        await backend.write(journalKey, migrated);
        await backend.write(snapshotKey, migrated);
        _generation = 1;
        await backend.remove(journalKey);
      }
      _ready = true;
      startupFailure = null;
    } catch (error) {
      startupFailure = error;
      rethrow;
    }
  }

  @override
  Future<void> write(String key, String value) => writeBatch({key: value});
  @override
  Future<void> remove(String key) => writeBatch({key: null});

  @override
  Future<void> writeBatch(Map<String, String?> changes) {
    final copy = Map<String, String?>.from(changes);
    final result = _tail.then((_) async {
      if (!_ready ||
          startupFailure != null ||
          backend.read(journalKey) != null) {
        await recover();
      }
      ensureWritable(copy.keys);
      final next = {..._values};
      for (final entry in copy.entries) {
        if (entry.value == null) {
          next.remove(entry.key);
        } else {
          next[entry.key] = entry.value!;
        }
      }
      final document = _encode(next, _generation + 1);
      await backend.write(journalKey, document);
      await backend.write(snapshotKey, document);
      _values = next;
      _generation++;
      // Failure here is retriable: the snapshot and journal agree exactly.
      await backend.remove(journalKey);
    });
    _tail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return result;
  }
}
