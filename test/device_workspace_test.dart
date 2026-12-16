import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/device_workspace.dart';
import 'package:taghra/core/config.dart';
import 'package:taghra/data/auth_repository.dart';
import 'package:taghra/data/device_workspace_repository.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/domain/account.dart';
import 'package:taghra/features/account/account_providers.dart';
import 'package:taghra/main.dart';

const _cart = 'taghra.cart.v1';

void main() {
  test(
    'retains legacy guest data and isolates accounts and projects on restart',
    () async {
      final backend = MemoryStore();
      await backend.write(_cart, 'legacy guest');
      final repository = JournaledDeviceWorkspaceRepository(
        backend,
        'project-1',
      );
      final guest = await repository.open();
      expect(guest.read(_cart), 'legacy guest');
      final original = backend.read(snapshotKey);
      final first = await repository.open(accountId: 'a|b');
      final second = await repository.open(accountId: 'b');
      expect(first.read(_cart), isNull);
      await first.write(_cart, 'first cart');
      expect(second.read(_cart), isNull);
      await second.write(_cart, 'second cart');
      expect(backend.read(snapshotKey), original);
      expect(backend.read(_cart), 'legacy guest');

      final restarted = JournaledDeviceWorkspaceRepository(
        backend,
        'project-1',
      );
      expect(
        (await restarted.open(accountId: 'a|b')).read(_cart),
        'first cart',
      );
      expect((await restarted.open(accountId: 'b')).read(_cart), 'second cart');
      expect((await restarted.open()).read(_cart), 'legacy guest');
      final otherProject = JournaledDeviceWorkspaceRepository(
        backend,
        'project-2',
      );
      expect((await otherProject.open(accountId: 'a|b')).read(_cart), isNull);
    },
  );

  test(
    'account journal recovers its prepared write without affecting the guest',
    () async {
      final backend = _InterruptibleStore();
      final repository = JournaledDeviceWorkspaceRepository(
        backend,
        'project-1',
      );
      final guest = await repository.open();
      await guest.write(_cart, 'guest cart');
      final account = await repository.open(accountId: 'a');
      backend.interrupt = true;
      await expectLater(
        account.write(_cart, 'prepared cart'),
        throwsA(isA<StorageFailure>()),
      );
      backend.interrupt = false;

      final restarted = JournaledDeviceWorkspaceRepository(
        backend,
        'project-1',
      );
      final recovered = await restarted.open(accountId: 'a');
      expect(recovered.read(_cart), 'prepared cart');
      expect(recovered.recoveredPendingWrite, isTrue);
      expect((await restarted.open()).read(_cart), 'guest cart');
    },
  );

  test('only client-safe keys and exact PKCE callback shape are accepted', () {
    const endpoint = 'https://fixture.example';
    String keyFor(String role) {
      final body = base64Url.encode(utf8.encode(jsonEncode({'role': role})));
      return 'header.$body.fixture';
    }

    expect(
      AppConfig.acceptsSupabase(endpoint, 'sb_publishable_fixture'),
      isTrue,
    );
    expect(AppConfig.acceptsSupabase(endpoint, keyFor('anon')), isTrue);
    expect(
      AppConfig.acceptsSupabase(endpoint, keyFor('service_role')),
      isFalse,
    );
    expect(AppConfig.acceptsSupabase(endpoint, 'sb_secret_fixture'), isFalse);
    expect(AppConfig.acceptsSupabase(endpoint, 'broken.key.fixture'), isFalse);
    expect(
      AppConfig.acceptsSupabase('http://fixture.example', keyFor('anon')),
      isFalse,
    );
    expect(
      AppConfig.acceptsSupabase('https://user@fixture.example', keyFor('anon')),
      isFalse,
    );
    expect(
      AppConfig.acceptsRecoveryCallback(
        Uri.parse('${AppConfig.recoveryRedirect}?code=fixture'),
      ),
      isTrue,
    );
    for (final url in [
      'com.taghra.taghra://wrong-host/?code=fixture',
      'com.taghra.taghra://auth-callback/wrong?code=fixture',
      'com.taghra.taghra://auth-callback/?code=a&code=b',
      'com.taghra.taghra://auth-callback/?code=a#access_token=fixture',
      'com.taghra.taghra://auth-callback/#access_token=fixture',
    ]) {
      expect(AppConfig.acceptsRecoveryCallback(Uri.parse(url)), isFalse);
    }
  });

  testWidgets(
    'workspace hides previous state while an account opens and ignores late loads',
    (tester) async {
      final auth = _Switcher();
      addTearDown(auth.changes.close);
      final stores = _ControlledWorkspaces();
      await tester.pumpWidget(
        DeviceWorkspace(
          auth: auth,
          stores: stores,
          app: (_) => const ConsumerWorkspaceText(),
        ),
      );
      await stores.complete(null, 'guest cart');
      await tester.pumpAndSettle();
      expect(find.text('guest cart'), findsOneWidget);

      auth.switchTo('a');
      await tester.pump();
      await tester.pump();
      expect(find.text('guest cart'), findsNothing);
      expect(find.bySemanticsLabel('Opening device workspace'), findsOneWidget);
      auth.switchTo('b');
      await tester.pump();
      await stores.complete('a', 'first account cart');
      await tester.pump();
      expect(find.text('first account cart'), findsNothing);

      await stores.complete('b', 'second account cart');
      await tester.pumpAndSettle();
      expect(find.text('second account cart'), findsOneWidget);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text('second account cart'), findsNothing);
      expect(find.text('guest cart'), findsOneWidget);
    },
  );

  testWidgets('production workspace route mounts without cloud configuration', (
    tester,
  ) async {
    await tester.pumpWidget(
      DeviceWorkspace(
        auth: NoAuthRepository(),
        stores: JournaledDeviceWorkspaceRepository(MemoryStore(), ''),
        app: (router) => TaghraApp(router: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start shopping manually'), findsOneWidget);
  });

  test(
    'cloud fallback carries no authenticated or cloud data by default',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(cloudCatalogProvider), isNull);
      expect(container.read(cloudHouseholdProvider), isNull);
      expect(await container.read(cloudMembershipsProvider.future), isEmpty);
      expect(container.read(selectedCloudHouseholdProvider), isNull);
    },
  );
}

class _InterruptibleStore extends MemoryStore {
  bool interrupt = false;

  @override
  Future<void> write(String key, String value) {
    if (interrupt && key.endsWith(snapshotKey)) throw const StorageFailure();
    return super.write(key, value);
  }
}

class _ControlledWorkspaces implements DeviceWorkspaceRepository {
  final _stores = <String?, Completer<LocalStore>>{};

  @override
  Future<LocalStore> open({String? accountId}) =>
      _stores.putIfAbsent(accountId, Completer<LocalStore>.new).future;

  Future<void> complete(String? id, String label) async {
    final store = MemoryStore();
    await store.write(_cart, label);
    _stores[id]!.complete(store);
  }
}

class ConsumerWorkspaceText extends ConsumerWidget {
  const ConsumerWorkspaceText({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      MaterialApp(home: Text(ref.watch(localStoreProvider).read(_cart)!));
}

class _Switcher implements AuthRepository {
  final changes = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? currentUser;

  @override
  bool get isConfigured => true;

  @override
  Stream<AuthUser?> get authChanges => changes.stream;

  void switchTo(String? id) {
    currentUser = id == null ? null : AuthUser(id: id, email: null);
    changes.add(currentUser);
  }

  @override
  Future<void> signOut() async => switchTo(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
