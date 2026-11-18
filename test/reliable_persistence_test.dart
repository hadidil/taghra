import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/persistence_frame.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/pantry_persistence.dart';
import 'package:taghra/data/persistence.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/purchase_completion.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/data/shopping_persistence.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/shopping.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/profile/profile_screen.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';
import 'package:taghra/features/shopping/trip_review_screen.dart';

class FaultStore extends MemoryStore {
  String? failWrite;
  bool failCleanup = false;
  @override
  Future<void> write(String key, String value) async {
    if (key == failWrite) throw const StorageFailure();
    await super.write(key, value);
  }

  @override
  Future<void> remove(String key) async {
    if (key == journalKey && failCleanup) throw const StorageFailure();
    await super.remove(key);
  }
}

class DelayedStore extends MemoryStore {
  final gate = Completer<void>();
  @override
  Future<void> write(String key, String value) async {
    await gate.future;
    await super.write(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await gate.future;
    await super.remove(key);
  }

  @override
  Future<void> writeBatch(Map<String, String?> changes) async {
    await gate.future;
    await super.writeBatch(changes);
  }
}

ProviderContainer openApp(LocalStore store) {
  final app = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  addTearDown(app.dispose);
  return app;
}

Future<ShoppingTrip> prepare(ProviderContainer app) async {
  app.read(cartProvider.notifier).addProducts([
    productById('chicken'),
    productById('eggs'),
  ]);
  app.read(activeTripProvider.notifier).start();
  app.read(activeTripProvider.notifier).toggle('chicken');
  await app.read(saveCoordinatorProvider).flush();
  final trip = app.read<ShoppingTrip?>(activeTripProvider);
  return trip!;
}

Future<Purchase> complete(
  LocalStore store,
  ShoppingTrip trip, {
  bool pantry = true,
}) => completePurchase(
  store,
  trip,
  removeBoughtFromCart: true,
  addToPantry: pantry,
  completedAt: DateTime(2026, 11, 17, 12),
);

void main() {
  testWidgets(
    'leaving a form does not abandon an approved pending profile save',
    (tester) async {
      final store = DelayedStore();
      final app = openApp(store);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ProfileScreen(),
                    ),
                  ),
                  child: const Text('Open household'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open household'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(ProfileScreen))).pop();
      await tester.pumpAndSettle();
      store.gate.complete();
      await tester.pumpAndSettle();
      await app.read(saveCoordinatorProvider).flush();
      expect(loadProfile(store).completedSetup, isTrue);
    },
  );

  test(
    'exclusive completion locks the UI while earlier writes are pending',
    () async {
      final queue = SaveCoordinator(MemoryStore());
      addTearDown(queue.dispose);
      final gate = Completer<void>();
      final earlier = queue.save(() => gate.future);
      final completion = queue.save(() async {}, exclusive: true);
      expect(queue.locked, isTrue);
      expect(queue.status.value.exclusive, isTrue);
      gate.complete();
      expect(await earlier, isTrue);
      expect(await completion, isTrue);
      expect(queue.status.value.exclusive, isFalse);
    },
  );

  test(
    'rapid Retry requests share one drain and do not replay jobs twice',
    () async {
      final queue = SaveCoordinator(MemoryStore());
      addTearDown(queue.dispose);
      var attempts = 0;
      var fail = true;
      expect(
        await queue.save(() async {
          attempts++;
          if (fail) throw const StorageFailure();
        }),
        isFalse,
      );
      fail = false;
      final first = queue.retry();
      final second = queue.retry();
      expect(identical(first, second), isTrue);
      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(attempts, 2);
    },
  );

  test(
    'real v1 cart, profile, pantry, trip and receipts migrate and reload',
    () async {
      final raw = MemoryStore();
      final items = [
        CartItem(
          productId: 'chicken',
          quantity: Quantity.of(800, Unit.g),
          quantityEdited: true,
          priority: ItemPriority.essential,
        ),
      ];
      await saveCart(raw, items);
      await saveProfile(
        raw,
        const HouseholdProfile(
          householdSize: 3,
          budget: Money.centimes(42000),
          restrictions: RestrictionsStatus.none,
        ),
      );
      await savePantry(raw, {
        'chicken': PantryItem(
          productId: 'chicken',
          level: StockLevel.have,
          quantity: Quantity.of(200, Unit.g),
          confirmedAt: DateTime(2026, 11, 17),
          source: PantrySource.manual,
        ),
      });
      final legacyTrip = ShoppingTrip.fromCart(
        items,
        id: 'legacy-trip',
        now: DateTime(2026, 11, 17),
        budget: const Money.centimes(42000),
      );
      await saveActiveTrip(raw, legacyTrip);
      await savePurchases(raw, [
        buildPurchase(
          legacyTrip.withLines([
            legacyTrip.lines.single.copyWith(
              checked: true,
              paid: const Money.centimes(3200),
            ),
          ]),
          id: 'old-receipt',
          completedAt: DateTime(2026, 11, 17, 10),
        ),
      ]);
      final originals = {for (final key in legacyKeys) key: raw.read(key)};
      final store = await JournaledStore.open(raw);
      expect(loadCart(store).single.quantityEdited, isTrue);
      expect(loadProfile(store).budget, const Money.centimes(42000));
      expect(loadPantry(store)['chicken']!.quantity, Quantity.of(200, Unit.g));
      expect(loadActiveTrip(store)!.id, 'legacy-trip');
      expect(loadPurchases(store).single.id, 'old-receipt');
      final app = openApp(store);
      app.read(cartProvider.notifier).increase('chicken');
      await app.read(saveCoordinatorProvider).flush();
      final reopened = await JournaledStore.open(raw);
      expect(loadCart(reopened).single.quantity, Quantity.of(850, Unit.g));
      expect(loadPurchases(reopened).single.spent, const Money.centimes(3200));
      for (final entry in originals.entries) {
        expect(raw.read(entry.key), entry.value);
      }
    },
  );

  test(
    'write failures remain visible and queued edits retry in order',
    () async {
      final raw = FaultStore();
      final store = await JournaledStore.open(raw);
      final queue = SaveCoordinator(store);
      addTearDown(queue.dispose);
      raw.failWrite = snapshotKey;
      final first = queue.save(() => store.write('example', 'first'));
      final second = queue.save(() => store.write('example', 'second'));
      expect(queue.status.value.phase, SavePhase.saving);
      expect(await first, isFalse);
      expect(await second, isFalse);
      expect(queue.status.value.phase, SavePhase.error);
      expect(store.read('example'), isNull);
      await expectLater(queue.flush(), throwsA(isA<StorageFailure>()));
      expect(await queue.retry(), isFalse);
      raw.failWrite = null;
      expect(await queue.retry(), isTrue);
      expect(store.read('example'), 'second');
      expect(queue.status.value.phase, SavePhase.saved);
      expect((await JournaledStore.open(raw)).read('example'), 'second');
    },
  );

  test('all legacy strings migrate without deleting their originals', () async {
    final raw = MemoryStore();
    for (final key in legacyKeys) {
      await raw.write(key, key == kCityKey ? 'Casablanca' : 'original:$key');
    }
    final store = await JournaledStore.open(raw);
    for (final key in legacyKeys) {
      expect(store.read(key), raw.read(key));
    }
    await store.write(kCityKey, 'Rabat');
    expect(raw.read(kCityKey), 'Casablanca');
    expect((await JournaledStore.open(raw)).read(kCityKey), 'Rabat');
  });

  test('migration failure is retryable and cannot erase legacy data', () async {
    final raw = FaultStore();
    await raw.write(kCityKey, 'Casablanca');
    raw.failWrite = snapshotKey;
    final store = await JournaledStore.open(raw);
    expect(store.recoveryRequired, isTrue);
    final queue = SaveCoordinator(store);
    addTearDown(queue.dispose);
    expect(queue.status.value.phase, SavePhase.error);
    raw.failWrite = null;
    expect(await queue.retry(), isTrue);
    expect(store.read(kCityKey), 'Casablanca');
    expect(raw.read(kCityKey), 'Casablanca');
  });

  test(
    'completion journal recovers all four collections after interruption',
    () async {
      final raw = FaultStore();
      final store = await JournaledStore.open(raw);
      final app = openApp(store);
      final trip = await prepare(app);
      await app
          .read(pantryProvider.notifier)
          .set(
            PantryItem(
              productId: 'chicken',
              level: StockLevel.have,
              quantity: Quantity.of(100, Unit.g),
              confirmedAt: DateTime(2026, 11, 17),
              source: PantrySource.manual,
            ),
          );
      raw.failWrite = snapshotKey;
      await expectLater(complete(store, trip), throwsA(isA<StorageFailure>()));
      expect(loadPurchases(store), isEmpty);
      expect(loadActiveTrip(store), isNotNull);
      expect(raw.read(journalKey), isNotNull);
      raw.failWrite = null;
      final reopened = await JournaledStore.open(raw);
      expect(reopened.recoveredPendingWrite, isTrue);
      expect(loadPurchases(reopened).single.id, 'trip:${trip.id}');
      expect(loadActiveTrip(reopened), isNull);
      expect(loadCart(reopened).map((item) => item.productId), ['eggs']);
      expect(
        loadPantry(reopened)['chicken']!.quantity,
        Quantity.of(1000, Unit.g),
      );
      for (var retry = 0; retry < 3; retry++) {
        await complete(reopened, trip);
      }
      expect(loadPurchases(reopened).length, 1);
      expect(
        loadPantry(reopened)['chicken']!.quantity,
        Quantity.of(1000, Unit.g),
      );
    },
  );

  test(
    'journal cleanup interruption cannot duplicate an acknowledged snapshot',
    () async {
      final raw = FaultStore();
      final store = await JournaledStore.open(raw);
      final trip = await prepare(openApp(store));
      raw.failCleanup = true;
      await expectLater(complete(store, trip), throwsA(isA<StorageFailure>()));
      expect(loadPurchases(store).length, 1);
      raw.failCleanup = false;
      final reopened = await JournaledStore.open(raw);
      await complete(reopened, trip);
      expect(loadPurchases(reopened).length, 1);
      expect(
        loadPantry(reopened)['chicken']!.quantity,
        Quantity.of(900, Unit.g),
      );
      expect(raw.read(journalKey), isNull);
    },
  );

  test(
    'failed journal preparation leaves the previous complete state',
    () async {
      final raw = FaultStore();
      final store = await JournaledStore.open(raw);
      final trip = await prepare(openApp(store));
      raw.failWrite = journalKey;
      await expectLater(complete(store, trip), throwsA(isA<StorageFailure>()));
      raw.failWrite = null;
      final reopened = await JournaledStore.open(raw);
      expect(loadActiveTrip(reopened)!.id, trip.id);
      expect(loadPurchases(reopened), isEmpty);
      expect(loadCart(reopened).length, 2);
      expect(loadPantry(reopened), isEmpty);
    },
  );

  test(
    'provider retries retain approval and publish only acknowledged completion',
    () async {
      final raw = FaultStore();
      final store = await JournaledStore.open(raw);
      final app = openApp(store);
      final trip = await prepare(app);
      raw.failWrite = snapshotKey;
      expect(
        await app
            .read(activeTripProvider.notifier)
            .finish(removeBoughtFromCart: true, addToPantry: true),
        isNull,
      );
      expect(app.read(activeTripProvider), isNotNull);
      expect(app.read(purchaseHistoryProvider), isEmpty);
      final queue = app.read(saveCoordinatorProvider);
      expect(queue.locked, isTrue);
      expect(
        () => app.read(cartProvider.notifier).increase('eggs'),
        throwsA(isA<StorageFailure>()),
      );
      expect(await queue.retry(), isFalse);
      raw.failWrite = null;
      expect(await queue.retry(), isTrue);
      expect(queue.locked, isFalse);
      expect(app.read(activeTripProvider), isNull);
      expect(app.read(purchaseHistoryProvider).single.id, 'trip:${trip.id}');
      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(900, Unit.g),
      );
      expect(await queue.retry(), isTrue);
      expect(app.read(purchaseHistoryProvider).length, 1);
    },
  );

  test(
    'concurrent duplicate finish requests share a single completion',
    () async {
      final store = await JournaledStore.open(MemoryStore());
      final app = openApp(store);
      await prepare(app);
      final trips = app.read(activeTripProvider.notifier);
      final first = trips.finish(removeBoughtFromCart: true, addToPantry: true);
      final second = trips.finish(
        removeBoughtFromCart: true,
        addToPantry: true,
      );
      final results = await Future.wait([first, second]);
      expect(results[0]!.id, results[1]!.id);
      expect(app.read(purchaseHistoryProvider).length, 1);
      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(900, Unit.g),
      );
    },
  );

  test(
    'pantry transfer remains opt-in even when existing pantry is unreadable',
    () async {
      final store = await JournaledStore.open(MemoryStore());
      final app = openApp(store);
      final trip = await prepare(app);
      await store.write(kPantryKey, '{unreadable original');
      await complete(store, trip, pantry: false);
      expect(store.read(kPantryKey), '{unreadable original');
      expect(loadPurchases(store).length, 1);
    },
  );

  test(
    'newer quantities and priorities survive completion and reload',
    () async {
      final raw = MemoryStore();
      final store = await JournaledStore.open(raw);
      final app = openApp(store);
      final trip = await prepare(app);
      final cart = app.read(cartProvider.notifier);
      cart.setQuantity('chicken', Quantity.of(1500, Unit.g));
      cart.setPriority('chicken', ItemPriority.essential);
      await app.read(saveCoordinatorProvider).flush();
      await complete(store, trip);
      final saved = loadCart(await JournaledStore.open(raw))
          .firstWhere((item) => item.productId == 'chicken');
      expect(saved.quantity, Quantity.of(1500, Unit.g));
      expect(saved.quantityEdited, isTrue);
      expect(saved.priority, ItemPriority.essential);
    },
  );

  test(
    'remove and re-add of the same product is a new cart revision',
    () async {
      final store = await JournaledStore.open(MemoryStore());
      final app = openApp(store);
      final trip = await prepare(app);
      app.read(cartProvider.notifier).remove('chicken');
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
      await app.read(saveCoordinatorProvider).flush();
      await complete(store, trip);
      expect(
        loadCart(store).any((item) => item.productId == 'chicken'),
        isTrue,
      );
    },
  );

  test(
    'legacy trips without revision tokens keep ambiguous cart items',
    () async {
      final store = await JournaledStore.open(MemoryStore());
      final app = openApp(store);
      await prepare(app);
      final json =
          jsonDecode(store.read(kActiveTripKey)!) as Map<String, dynamic>;
      for (final line in json['lines'] as List) {
        (line as Map).remove('cartRevision');
      }
      await store.write(kActiveTripKey, jsonEncode(json));
      final trip = loadActiveTrip(store)!;
      await complete(store, trip);
      expect(loadCart(store).length, 2);
    },
  );

  test(
    'unreadable snapshots and journals are retained and block replacement',
    () async {
      for (final key in [snapshotKey, journalKey]) {
        final raw = MemoryStore();
        await raw.write(key, 'original damaged document');
        final store = await JournaledStore.open(raw);
        expect(store.recoveryRequired, isTrue);
        await expectLater(
          store.write(kCityKey, 'new'),
          throwsA(isA<StorageFailure>()),
        );
        expect(raw.read(key), 'original damaged document');
      }
    },
  );

  test(
    'partly corrupted collections preserve original bytes and block overwrites',
    () async {
      final raw = MemoryStore();
      final original = jsonEncode([
        {'bad': true},
        {
          'productId': 'eggs',
          'quantity': {'amount': 12, 'dimension': 'each'},
          'rangeLow': null,
          'rangeHigh': null,
          'priority': 'flexible',
          'source': 'manual',
          'quantityEdited': false,
        },
      ]);
      await raw.write(kCartKey, original);
      final store = await JournaledStore.open(raw);
      expect(loadCart(store).single.productId, 'eggs');
      expect(store.corruptKeys, contains(kCartKey));
      expect(() => saveCart(store, []), throwsA(isA<StorageFailure>()));
      expect(store.read(kCartKey), original);
      expect(raw.read(kCartKey), original);
    },
  );

  testWidgets('save banner shows saving, failure, retry and acknowledgement', (
    tester,
  ) async {
    final store = MemoryStore();
    final queue = SaveCoordinator(store);
    addTearDown(queue.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          saveCoordinatorProvider.overrideWithValue(queue),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PersistenceFrame(
              onHistory: () {},
              child: const Text('Grocery draft'),
            ),
          ),
        ),
      ),
    );
    var fail = true;
    final gate = Completer<void>();
    final result = queue.save(() async {
      await gate.future;
      if (fail) throw const StorageFailure();
      await store.write(kCityKey, 'Casablanca');
    });
    await tester.pump();
    expect(find.text('Saving on this device…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    expect(find.text('Retry'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Saved on this device'), findsOneWidget);
    expect(store.read(kCityKey), 'Casablanca');
  });

  testWidgets('trip review explicitly identifies newer cart edits to keep', (
    tester,
  ) async {
    final store = MemoryStore();
    final app = openApp(store);
    await prepare(app);
    app.read(cartProvider.notifier).increase('chicken');
    await app.read(saveCoordinatorProvider).flush();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const MaterialApp(home: TripReviewScreen()),
      ),
    );
    expect(
      find.textContaining('Cart changes to keep: Chicken'),
      findsOneWidget,
    );
  });
}
