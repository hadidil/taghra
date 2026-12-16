import 'dart:convert';

import 'journaled_store.dart';
import 'local_store.dart';

abstract interface class DeviceWorkspaceRepository {
  Future<LocalStore> open({String? accountId});
}

class JournaledDeviceWorkspaceRepository implements DeviceWorkspaceRepository {
  JournaledDeviceWorkspaceRepository(this._storage, this._project);

  final LocalStore _storage;
  final String _project;
  final _open = <String?, Future<LocalStore>>{};

  @override
  Future<LocalStore> open({String? accountId}) async {
    final current = _open.putIfAbsent(accountId, () {
      if (accountId == null) return JournaledStore.open(_storage);
      final scope = base64Url.encode(
        utf8.encode(jsonEncode([_project, accountId])),
      );
      return JournaledStore.open(_ScopedStore(_storage, 'workspace.$scope.'));
    });
    try {
      return await current;
    } catch (_) {
      if (identical(_open[accountId], current)) _open.remove(accountId);
      rethrow;
    }
  }
}

class _ScopedStore extends LocalStore {
  _ScopedStore(this._storage, this._prefix);

  final LocalStore _storage;
  final String _prefix;

  @override
  String? read(String key) => _storage.read('$_prefix$key');

  @override
  Future<void> write(String key, String value) =>
      _storage.write('$_prefix$key', value);

  @override
  Future<void> remove(String key) => _storage.remove('$_prefix$key');

  @override
  Future<void> writeBatch(Map<String, String?> changes) => _storage.writeBatch(
    changes.map((key, value) => MapEntry('$_prefix$key', value)),
  );
}
