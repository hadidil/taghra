import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/router.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/pantry_persistence.dart';
import 'package:taghra/data/persistence.dart';
import 'package:taghra/data/product_catalog.dart';
import 'package:taghra/data/purchase_completion.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/data/shopping_persistence.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/product.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/shopping.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/cart/cart_screen.dart';
import 'package:taghra/features/cart/manual_item_sheet.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/budget/price_entry_sheet.dart';
import 'package:taghra/features/pantry/pantry_screen.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/profile/profile_screen.dart';
import 'package:taghra/features/shop/current_selection.dart';
import 'package:taghra/features/shop/grocery_home_screen.dart';
import 'package:taghra/features/shop/product_preferences.dart';
import 'package:taghra/features/shop/product_selection_screen.dart';
import 'package:taghra/features/shop/selected_categories.dart';
import 'package:taghra/features/shopping/purchase_history_screen.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';
import 'package:taghra/features/shopping/shopping_screen.dart';
import 'package:taghra/main.dart';

class _FailingBackend extends MemoryStore {
  bool failSnapshot = false;
  @override
  Future<void> write(String key, String value) async {
    if (failSnapshot && key == snapshotKey) throw const StorageFailure();
    await super.write(key, value);
  }
}

ProviderContainer _app(LocalStore store) {
  final app = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  addTearDown(app.dispose);
  return app;
}

Product _custom({
  String id = 'custom:local-rice-500g',
  String name = 'Rice sealed 500 g',
  Unit unit = Unit.pack,
  ProductForm form = ProductForm.sealedPack,
  Quantity? contents = const Quantity.base(500, Dimension.mass),
  String? parent = 'rice',
}) => Product(
  id: id,
  name: name,
  categoryId: 'staples',
  aliases: const ['riz maison', 'روز'],
  defaultUnit: unit,
  form: form,
  packContents: contents,
  genericProductId: parent,
  isCustom: true,
);

Future<bool> _save(
  ProviderContainer app,
  Product p,
  Quantity q, {
  Unit? unit,
  bool merge = false,
  bool editing = false,
  String notes = 'Check the label',
  String category = 'staples',
  ItemPriority priority = ItemPriority.essential,
}) => app
    .read(cartProvider.notifier)
    .saveManual(
      product: p,
      quantity: q,
      displayUnit: unit ?? p.defaultUnit,
      categoryId: category,
      priority: priority,
      notes: notes,
      merge: merge,
      editing: editing,
    );

Future<void> _pumpApp(WidgetTester tester, ProviderContainer app) async {
  appRouter.go('/home');
  await tester.pumpWidget(
    UncontrolledProviderScope(container: app, child: const TaghraApp()),
  );
  await tester.pumpAndSettle();
}

Future<void> _openHomeLink(WidgetTester tester, String label) async {
  final link = find.text(label).hitTestable().first;
  // Home uses a scrollable list so every saved-data destination stays reachable.
  await tester.ensureVisible(
    find
        .descendant(
          of: find.byType(GroceryHomeScreen),
          matching: find.text(label),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tester.tap(link);
  await tester.pumpAndSettle();
}

void main() {
  group('explicit product units and exact quantities', () {
    test('catalog identities and multilingual aliases stay stable', () {
      expect(
        kSeedProducts.map((p) => p.id).toSet().length,
        kSeedProducts.length,
      );
      for (final p in kSeedProducts) {
        p.validate();
        expect(p.accepts(Quantity.of(1, p.defaultUnit)), isTrue);
      }
      expect(productById('rice').defaultUnit, Unit.kg);
      expect(productById('milk').dimension, Dimension.volume);
      expect(productById('garlic').defaultUnit, Unit.bulb);
      expect(productById('tuna').form, ProductForm.sealedPack);
      expect(productById('tuna').packContents, isNull);
      expect(productById('chicken').matches('دجاج'), isTrue);
      expect(productById('chicken').matches('poulet'), isTrue);
    });

    test('decimal conversions preserve every gram and millilitre', () {
      expect(Quantity.parse('1,001', Unit.kg), Quantity.of(1001, Unit.g));
      expect(Quantity.parse('0.075', Unit.l), Quantity.of(75, Unit.ml));
      final q = Quantity.parse('1001', Unit.g);
      expect(q.numberIn(Unit.kg), '1.001');
      expect(Quantity.parse(q.numberIn(Unit.kg), Unit.kg), q);
      expect(q.format(), '1.001 kg');
    });

    test('invalid, fractional indivisible and overflowing quantities fail', () {
      for (final input in ['NaN', 'Infinity', '-1', '0', '1e3', '', '1.0001']) {
        expect(() => Quantity.parse(input, Unit.kg), throwsFormatException);
      }
      for (final unit in Unit.values.where((u) => u.toBase == 1)) {
        expect(() => Quantity.parse('0.5', unit), throwsFormatException);
      }
      expect(() => Quantity.of(1.5, Unit.pack), throwsFormatException);
      expect(
        () => Quantity.parse('9223372036854775807000', Unit.kg),
        throwsFormatException,
      );
      expect(
        () => Quantity.of(1, Unit.kg).convertTo(Unit.l),
        throwsA(isA<IncompatibleUnitsException>()),
      );
      expect(productById('rice').accepts(Quantity.of(1, Unit.each)), isFalse);
    });

    test('sealed prices round purchase cost to whole packs in centimes', () {
      final price = PackPrice(
        price: Money.centimes(350),
        packSize: Quantity.of(70, Unit.g),
        wholePacks: true,
      );
      expect(
        price.purchaseQuantityFor(Quantity.of(100, Unit.g)),
        Quantity.of(140, Unit.g),
      );
      expect(price.costFor(Quantity.of(100, Unit.g)), Money.centimes(700));
      expect(price.costFor(Quantity.of(140, Unit.g)), Money.centimes(700));
      expect(price.costFor(Quantity.of(141, Unit.g)), Money.centimes(1050));
      expect(price.pricePer(Unit.kg), Money.centimes(5000));
      final loose = PackPrice(
        price: Money.centimes(1200),
        packSize: Quantity.of(1, Unit.kg),
      );
      expect(loose.costFor(Quantity.of(750, Unit.g)), Money.centimes(900));
      expect(
        () => price.costFor(Quantity.of(2, Unit.pack)),
        throwsA(isA<IncompatibleUnitsException>()),
      );
    });

    test('product forms reject fabricated pack conversions', () {
      expect(_custom().accepts(Quantity.of(2, Unit.pack)), isTrue);
      expect(_custom().accepts(Quantity.of(1, Unit.kg)), isFalse);
      expect(_custom(contents: null).packContents, isNull);
      expect(() => _custom(unit: Unit.kg).validate(), throwsFormatException);
      expect(
        () => _custom(form: ProductForm.loose).validate(),
        throwsFormatException,
      );
    });
  });

  test(
    'a whole-pack quote requires explicit quantity approval before a new trip',
    () async {
      final app = _app(MemoryStore());
      final p = productById('tomato_paste');
      await _save(app, p, Quantity.of(100, Unit.g));
      await app
          .read(priceObservationsProvider.notifier)
          .add(
            PriceObservation(
              productId: p.id,
              price: PackPrice(
                price: Money.centimes(350),
                packSize: Quantity.of(70, Unit.g),
                wholePacks: true,
              ),
              store: 'Market',
              city: 'Rabat',
              observedAt: DateTime.now(),
              source: PriceSource.user,
              verification: VerificationStatus.userConfirmed,
            ),
            useCityForBudget: true,
          );
      final line = app.read(budgetSummaryProvider).lines.single;
      expect(line.cost, Money.centimes(700));
      expect(line.needsPackReview, isTrue);
      expect(app.read(cartProvider).single.quantity, Quantity.of(100, Unit.g));
      expect(
        () => app.read(activeTripProvider.notifier).start(),
        throwsFormatException,
      );
      expect(await app.read(approveWholePackProvider)(line), isTrue);
      await app.read(saveCoordinatorProvider).flush();
      app.read(activeTripProvider.notifier).start();
      expect(
        app.read(activeTripProvider)?.lines.single.bought,
        Quantity.of(140, Unit.g),
      );
      await app.read(saveCoordinatorProvider).flush();
    },
  );

  test(
    'duplicate persisted cart IDs require recovery instead of being merged',
    () async {
      final store = MemoryStore();
      final item = CartItem(
        productId: 'rice',
        quantity: Quantity.of(1, Unit.kg),
      );
      final raw = encodeCart([item, item]);
      await store.write(kCartKey, raw);
      expect(loadCart(store).length, 1);
      expect(store.corruptKeys, contains(kCartKey));
      expect(
        () => store.ensureWritable([kCartKey]),
        throwsA(isA<StorageFailure>()),
      );
      expect(store.read(kCartKey), raw);
    },
  );

  group('manual cart and durable identity', () {
    test('direct additions, notes, category and chosen units survive restart without preferences', () async {
      final backend = MemoryStore();
      final store = await JournaledStore.open(backend);
      await saveProductPreferences(store, {'rice': ProductPreference.avoid});
      final prefsBefore = store.read(kProductPrefsKey);
      final app = _app(store);
      expect(
        await _save(
          app,
          productById('rice'),
          Quantity.of(750, Unit.g),
          unit: Unit.g,
          notes: 'Brown rice',
          category: 'other',
        ),
        isTrue,
      );
      final revision = app.read(cartProvider).single.revision;
      app
          .read(profileProvider.notifier)
          .save(const HouseholdProfile(householdSize: 5, completedSetup: true));
      await app.read(saveCoordinatorProvider).flush();
      final restart = _app(await JournaledStore.open(backend));
      final item = restart.read(cartProvider).single;
      expect(item.quantity, Quantity.of(750, Unit.g));
      expect(item.quantityLabel, '750 g');
      expect(item.displayUnit, Unit.g);
      expect(item.notes, 'Brown rice');
      expect(item.categoryId, 'other');
      expect(item.priority, ItemPriority.essential);
      expect(item.quantityEdited, isTrue);
      expect(item.revision, revision);
      expect(store.read(kProductPrefsKey), prefsBefore);
      expect(
        restart.read(productPreferencesProvider)['rice'],
        ProductPreference.avoid,
      );
    });

    test(
      'custom product identity, aliases and pack contents round trip',
      () async {
        final backend = MemoryStore();
        final app = _app(await JournaledStore.open(backend));
        final p = _custom();
        expect(await _save(app, p, Quantity.of(2, Unit.pack)), isTrue);
        final restart = _app(await JournaledStore.open(backend));
        final loaded = restart.read(productCatalogProvider).byId(p.id);
        expect(loaded.id, p.id);
        expect(loaded.isCustom, isTrue);
        expect(loaded.packContents, Quantity.of(500, Unit.g));
        expect(loaded.canonicalId, 'rice');
        expect(loaded.matches('روز'), isTrue);
        expect(restart.read(cartProvider).single.productId, p.id);
        expect(
          restart.read(cartProvider).single.quantity,
          Quantity.of(2, Unit.pack),
        );
        expect(restart.read(productPreferencesProvider), isEmpty);
      },
    );

    test('free-text custom products work with unknown pack contents', () async {
      final app = _app(MemoryStore());
      final p = _custom(
        id: 'custom:free-text',
        name: 'Market spice',
        unit: Unit.g,
        form: ProductForm.loose,
        contents: null,
        parent: null,
      );
      expect(await _save(app, p, Quantity.of(35, Unit.g)), isTrue);
      expect(app.read(productCatalogProvider).byId(p.id).packContents, isNull);
      expect(app.read(cartProvider).single.quantity, Quantity.of(35, Unit.g));
      expect(app.read(productPreferencesProvider), isEmpty);
    });

    test(
      'duplicates require explicit merge and preserve existing choices',
      () async {
        final app = _app(MemoryStore());
        final p = productById('rice');
        await _save(
          app,
          p,
          Quantity.of(500, Unit.g),
          unit: Unit.g,
          notes: 'Keep this note',
          category: 'other',
        );
        final revision = app.read(cartProvider).single.revision;
        expect(
          () => _save(app, p, Quantity.of(1, Unit.kg)),
          throwsFormatException,
        );
        await _save(
          app,
          p,
          Quantity.of(1, Unit.kg),
          merge: true,
          notes: 'Do not replace',
          priority: ItemPriority.optional,
        );
        final item = app.read(cartProvider).single;
        expect(item.quantity, Quantity.of(1500, Unit.g));
        expect(item.notes, 'Keep this note');
        expect(item.categoryId, 'other');
        expect(item.displayUnit, Unit.g);
        expect(item.priority, ItemPriority.essential);
        expect(item.revision, isNot(revision));
        expect(
          () => _save(app, p, Quantity.of(1, Unit.pack), merge: true),
          throwsFormatException,
        );
      },
    );

    test('bulk duplicates and pack variants never merge silently', () async {
      final app = _app(MemoryStore());
      final rice = productById('rice');
      expect(app.read(cartProvider.notifier).addProducts([rice, rice]), 1);
      await app.read(saveCoordinatorProvider).flush();
      await _save(app, _custom(), Quantity.of(2, Unit.pack));
      await _save(
        app,
        _custom(id: 'custom:rice-1kg', contents: Quantity.of(1, Unit.kg)),
        Quantity.of(1, Unit.pack),
      );
      expect(app.read(cartProvider).map((i) => i.productId), [
        'rice',
        'custom:local-rice-500g',
        'custom:rice-1kg',
      ]);
      expect(app.read(cartProvider).first.quantity, Quantity.of(1, Unit.kg));
      expect(
        () => _save(
          app,
          _custom(contents: Quantity.of(1, Unit.kg)),
          Quantity.of(1, Unit.pack),
          editing: true,
        ),
        throwsFormatException,
      );
    });

    test('editing and removal preserve preferences and persist', () async {
      final store = MemoryStore();
      final app = _app(store);
      final p = _custom();
      await _save(app, p, Quantity.of(1, Unit.pack));
      await _save(
        app,
        p,
        Quantity.of(3, Unit.pack),
        editing: true,
        notes: 'Updated',
        priority: ItemPriority.flexible,
      );
      expect(_app(store).read(cartProvider).single.notes, 'Updated');
      app.read(cartProvider.notifier).remove(p.id);
      await app.read(saveCoordinatorProvider).flush();
      expect(_app(store).read(cartProvider), isEmpty);
      expect(loadCustomProducts(store).containsKey(p.id), isTrue);
      expect(
        () => _save(app, p, Quantity.of(1, Unit.pack), editing: true),
        throwsFormatException,
      );
    });

    test('failed catalog/cart transaction is recoverable without an orphan reference', () async {
      final backend = _FailingBackend();
      final store = await JournaledStore.open(backend);
      final app = _app(store);
      final p = _custom();
      backend.failSnapshot = true;
      expect(await _save(app, p, Quantity.of(2, Unit.pack)), isFalse);
      expect(app.read(cartProvider), isEmpty);
      expect(app.read(productCatalogProvider).byId(p.id).isUnavailable, isTrue);
      expect(
        app.read(saveCoordinatorProvider).status.value.phase,
        SavePhase.error,
      );
      expect(app.read(saveCoordinatorProvider).locked, isTrue);
      expect(backend.read(journalKey), isNotNull);
      backend.failSnapshot = false;
      final recovered = await JournaledStore.open(backend);
      expect(recovered.recoveredPendingWrite, isTrue);
      final restart = _app(recovered);
      expect(restart.read(cartProvider).single.productId, p.id);
      expect(
        restart.read(productCatalogProvider).byId(p.id).packContents,
        Quantity.of(500, Unit.g),
      );
      expect(await app.read(saveCoordinatorProvider).retry(), isTrue);
      expect(await app.read(saveCoordinatorProvider).retry(), isTrue);
      expect(app.read(cartProvider).length, 1);
      expect(loadCart(await JournaledStore.open(backend)).length, 1);
    });

    for (final transfer in [false, true]) {
      test(
        'custom trip restarts and completes idempotently; pantry=$transfer',
        () async {
          final backend = MemoryStore();
          final app = _app(await JournaledStore.open(backend));
          final p = _custom();
          await _save(app, p, Quantity.of(2, Unit.pack), notes: 'Sealed only');
          app.read(activeTripProvider.notifier).start();
          app.read(activeTripProvider.notifier).toggle(p.id);
          await app.read(saveCoordinatorProvider).flush();
          final store = await JournaledStore.open(backend);
          final restart = _app(store);
          final trip = restart.read<ShoppingTrip?>(activeTripProvider)!;
          expect(trip.lines.single.notes, 'Sealed only');
          final purchase = await restart
              .read(activeTripProvider.notifier)
              .finish(removeBoughtFromCart: true, addToPantry: transfer);
          expect(purchase, isNotNull);
          // Replay the original approved trip after a restart as well as in-process.
          await completePurchase(
            store,
            trip,
            removeBoughtFromCart: true,
            addToPantry: transfer,
            completedAt: DateTime.now(),
          );
          final reloaded = await JournaledStore.open(backend);
          expect(loadPurchases(reloaded).length, 1);
          expect(
            loadPurchases(reloaded).single.items.single.notes,
            'Sealed only',
          );
          expect(
            loadPurchases(reloaded).single.items.single.categoryId,
            'staples',
          );
          expect(loadActiveTrip(reloaded), isNull);
          expect(loadCart(reloaded), isEmpty);
          expect(
            loadPantry(reloaded)[p.id]?.quantity,
            transfer ? Quantity.of(2, Unit.pack) : null,
          );
          expect(loadCustomProducts(reloaded)[p.id]?.name, p.name);
        },
      );
    }

    test('manual edits during a trip retain the newer cart revision', () async {
      final app = _app(await JournaledStore.open(MemoryStore()));
      final p = _custom();
      await _save(app, p, Quantity.of(2, Unit.pack));
      app.read(activeTripProvider.notifier).start();
      app.read(activeTripProvider.notifier).toggle(p.id);
      await app.read(saveCoordinatorProvider).flush();
      await _save(
        app,
        p,
        Quantity.of(3, Unit.pack),
        editing: true,
        notes: 'New request',
      );
      await app
          .read(activeTripProvider.notifier)
          .finish(removeBoughtFromCart: true);
      expect(app.read(cartProvider).single.quantity, Quantity.of(3, Unit.pack));
      expect(app.read(cartProvider).single.notes, 'New request');
      expect(
        app.read(purchaseHistoryProvider).single.items.single.bought,
        Quantity.of(2, Unit.pack),
      );
    });
  });

  group('migration and malformed data', () {
    test('v1 cart is preserved in v2 with incompatible legacy quantity until explicit correction', () async {
      final backend = MemoryStore();
      final raw = jsonEncode([
        {
          'productId': 'rice',
          'quantity': {'amount': 1, 'dimension': 'each'},
          'priority': 'flexible',
          'source': 'manual',
          'quantityEdited': true,
        },
      ]);
      await backend.write(kCartKey, raw);
      final store = await JournaledStore.open(backend);
      final app = _app(store);
      final old = app.read(cartProvider).single;
      expect(old.quantity, Quantity.of(1, Unit.each));
      expect(old.notes, '');
      expect(old.displayUnit, isNull);
      expect(old.revision, isNull);
      expect(store.recoveryRequired, isFalse);
      expect(
        () => app.read(activeTripProvider.notifier).start(),
        throwsFormatException,
      );
      expect(backend.read(kCartKey), raw);
      await _save(
        app,
        productById('rice'),
        Quantity.of(750, Unit.g),
        unit: Unit.g,
        editing: true,
      );
      final loaded = loadCart(await JournaledStore.open(backend)).single;
      expect(loaded.quantity, Quantity.of(750, Unit.g));
      expect(loaded.revision, isNotNull);
      expect(backend.read(kCartKey), raw);
    });

    test(
      'existing v2 snapshot keeps revision and all unchanged records',
      () async {
        final backend = MemoryStore();
        final store = await JournaledStore.open(backend);
        await saveCart(store, [
          CartItem(
            productId: 'rice',
            quantity: Quantity.of(1, Unit.kg),
            quantityEdited: true,
            revision: 'original-revision',
          ),
        ]);
        await saveProductPreferences(store, {
          'eggs': ProductPreference.buyOccasionally,
        });
        final app = _app(await JournaledStore.open(backend));
        await _save(app, _custom(), Quantity.of(1, Unit.pack));
        final loaded = await JournaledStore.open(backend);
        expect(loadCart(loaded).first.revision, 'original-revision');
        expect(
          loadProductPreferences(loaded)['eggs'],
          ProductPreference.buyOccasionally,
        );
        expect(loadCart(loaded).length, 2);
      },
    );

    test(
      'malformed custom data is retained and cannot be overwritten',
      () async {
        final backend = MemoryStore();
        const raw = '[{"id":"custom:broken","defaultUnit":"imaginary"}]';
        await backend.write(customProductsKey, raw);
        final store = await JournaledStore.open(backend);
        final app = _app(store);
        expect(app.read(customProductsProvider), isEmpty);
        expect(store.corruptKeys, contains(customProductsKey));
        expect(
          () => _save(app, _custom(), Quantity.of(1, Unit.pack)),
          throwsA(isA<StorageFailure>()),
        );
        expect(store.read(customProductsKey), raw);
        expect(backend.read(customProductsKey), raw);
        expect(loadCart(store), isEmpty);
      },
    );

    test(
      'duplicate catalog IDs are flagged while original bytes remain',
      () async {
        final store = MemoryStore();
        final record = productToJson(_custom());
        final raw = jsonEncode([record, record]);
        await store.write(customProductsKey, raw);
        expect(loadCustomProducts(store).length, 1);
        expect(store.corruptKeys, contains(customProductsKey));
        expect(store.read(customProductsKey), raw);
      },
    );

    test('legacy price sale basis stays unconfirmed until reviewed', () async {
      final store = MemoryStore();
      await store.write(
        kPricesKey,
        jsonEncode([
          {
            'productId': 'rice',
            'priceCentimes': 1200,
            'packSize': {'amount': 1000, 'dimension': 'mass'},
            'store': 'Market',
            'city': 'Rabat',
            'observedAt': '2026-11-17T12:00:00.000Z',
            'source': 'user',
            'verification': 'userConfirmed',
          },
        ]),
      );
      final observations = loadPriceObservations(store);
      expect(observations.single.price.wholePacks, isNull);
      final budget = calculateBudget(
        items: [CartItem(productId: 'rice', quantity: Quantity.of(1, Unit.kg))],
        observations: observations,
        budget: Money.centimes(50000),
        now: DateTime.utc(2026, 11, 17, 13),
        city: 'Rabat',
      );
      expect(budget.lines.single.grade, PriceGrade.reported);
      expect(budget.status, BudgetStatus.pending);
    });
  });

  testWidgets(
    'manual quantity and price quantity unit switches keep exact amounts',
    (tester) async {
      final app = _app(MemoryStore());
      final rice = productById('rice');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: MaterialApp(
            home: Scaffold(body: ManualItemSheet(product: rice)),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('manual-quantity')), '1.001');
      await tester.tap(find.byKey(const ValueKey('manual-unit-kg')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('g').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('manual-quantity')))
            .controller!
            .text,
        '1001',
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: MaterialApp(
            home: Scaffold(
              body: PriceEntrySheet(
                product: rice,
                item: CartItem(
                  productId: rice.id,
                  quantity: Quantity.of(1, Unit.kg),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('price-quantity')), '1.001');
      await tester.tap(find.widgetWithText(ChoiceChip, 'g'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('price-quantity')))
            .controller!
            .text,
        '1001',
      );
    },
  );

  testWidgets(
    'user-entered sealed contents convert exactly without changing pack counts',
    (tester) async {
      final app = _app(MemoryStore());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: app,
          child: MaterialApp(
            home: Scaffold(
              body: ManualItemSheet(variantOf: productById('rice')),
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('manual-pack-contents')),
        '500',
      );
      await tester.ensureVisible(
        find.byKey(const Key('manual-pack-contents-unit')),
      );
      await tester.tap(find.byKey(const Key('manual-pack-contents-unit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('kg').last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('manual-pack-contents')))
            .controller!
            .text,
        '0.5',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('manual-quantity')))
            .controller!
            .text,
        '1',
      );
    },
  );

  group('selection independence and saved navigation', () {
    test('hidden categories are excluded without losing independent draft selections', () async {
      final store = MemoryStore();
      final app = _app(store);
      app
          .read(productPreferencesProvider.notifier)
          .set('chicken', ProductPreference.buyRegularly);
      final selection = app.read(currentSelectionProvider.notifier);
      expect(app.read(currentSelectionProvider), isEmpty);
      selection.toggle('chicken');
      selection.toggle('tomatoes');
      final visible = visibleSelection(kSeedProducts, {
        'vegetables',
      }, app.read(currentSelectionProvider));
      expect(visible.map((p) => p.id), ['tomatoes']);
      selection.removeAll(visible.map((p) => p.id));
      await app.read(saveCoordinatorProvider).flush();
      final restart = _app(store);
      expect(restart.read(currentSelectionProvider), {'chicken'});
      expect(restart.read(productPreferencesProvider), {
        'chicken': ProductPreference.buyRegularly,
      });
      expect(restart.read(cartProvider), isEmpty);
    });

    test('malformed selection draft remains available for recovery', () async {
      final store = MemoryStore();
      const raw = '["rice", "unknown-product"]';
      await store.write(currentSelectionKey, raw);
      final app = _app(store);
      expect(app.read(currentSelectionProvider), isEmpty);
      expect(store.corruptKeys, contains(currentSelectionKey));
      app.read(currentSelectionProvider.notifier).toggle('eggs');
      expect(await app.read(saveCoordinatorProvider).retry(), isFalse);
      expect(store.read(currentSelectionKey), raw);
    });

    testWidgets(
      'custom item form creates a stable identity without saved preferences',
      (tester) async {
        final store = MemoryStore();
        final app = _app(store);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: app,
            child: const MaterialApp(home: Scaffold(body: ManualItemSheet())),
          ),
        );
        await tester.enterText(
          find.byKey(const Key('manual-name')),
          'Market olives',
        );
        await tester.enterText(find.byKey(const Key('manual-quantity')), '3');
        await tester.enterText(
          find.byKey(const Key('manual-notes')),
          'No brine',
        );
        await tester.ensureVisible(find.byKey(const Key('manual-save')));
        await tester.tap(find.byKey(const Key('manual-save')));
        await tester.pumpAndSettle();
        final item = loadCart(store).single;
        expect(item.productId, startsWith('custom:'));
        expect(item.quantity, Quantity.of(3, Unit.each));
        expect(item.notes, 'No brine');
        expect(
          loadCustomProducts(store)[item.productId]?.name,
          'Market olives',
        );
        expect(loadProductPreferences(store), isEmpty);
      },
    );

    testWidgets(
      'sealed pack form rejects fractional packs and has no inferred size',
      (tester) async {
        final app = _app(MemoryStore());
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: app,
            child: MaterialApp(
              home: Scaffold(
                body: ManualItemSheet(product: productById('tuna')),
              ),
            ),
          ),
        );
        await tester.enterText(find.byKey(const Key('manual-quantity')), '1.5');
        await tester.ensureVisible(find.byKey(const Key('manual-save')));
        await tester.tap(find.byKey(const Key('manual-save')));
        await tester.pumpAndSettle();
        expect(app.read(cartProvider), isEmpty);
        expect(
          find.text('Use whole packs/items or an exact amount in g/ml'),
          findsOneWidget,
        );
        expect(productById('tuna').packContents, isNull);
      },
    );

    testWidgets(
      'category selection cannot add hidden preferences or hidden draft items',
      (tester) async {
        final app = _app(MemoryStore());
        app
            .read(productPreferencesProvider.notifier)
            .set('chicken', ProductPreference.buyRegularly);
        app.read(currentSelectionProvider.notifier).toggle('chicken');
        app.read(selectedCategoriesProvider.notifier).toggle('vegetables');
        await app.read(saveCoordinatorProvider).flush();
        await _pumpApp(tester, app);
        await _openHomeLink(tester, 'Browse groceries');
        expect(find.byType(ProductSelectionScreen), findsOneWidget);
        expect(find.text('Add 0 to cart'), findsOneWidget);
        expect(find.text('Chicken'), findsNothing);
        await tester.tap(find.widgetWithText(CheckboxListTile, 'Tomatoes'));
        await tester.pumpAndSettle();
        expect(find.text('Add 1 to cart'), findsOneWidget);
        await tester.tap(find.text('Add 1 to cart'));
        await tester.pumpAndSettle();
        expect(find.byType(CartScreen), findsOneWidget);
        expect(app.read(cartProvider).map((i) => i.productId), ['tomatoes']);
        expect(app.read(currentSelectionProvider), {'chicken'});
        expect(
          app.read(productPreferencesProvider)['chicken'],
          ProductPreference.buyRegularly,
        );
      },
    );

    testWidgets(
      'home opens saved data and back preserves cart and unfinished trip',
      (tester) async {
        final backend = MemoryStore();
        final first = _app(await JournaledStore.open(backend));
        final p = _custom();
        await _save(first, p, Quantity.of(2, Unit.pack));
        first.read(activeTripProvider.notifier).start();
        first.read(activeTripProvider.notifier).toggle(p.id);
        await first.read(saveCoordinatorProvider).flush();
        await first
            .read(activeTripProvider.notifier)
            .finish(removeBoughtFromCart: false, addToPantry: true);
        first.read(activeTripProvider.notifier).start();
        first.read(activeTripProvider.notifier).toggle(p.id);
        await first.read(saveCoordinatorProvider).flush();
        final app = _app(await JournaledStore.open(backend));
        final tripId = app.read(activeTripProvider)?.id;
        await _pumpApp(tester, app);
        final destinations = <String, Type>{
          'Saved cart': CartScreen,
          'Pantry': PantryScreen,
          'Shopping history': PurchaseHistoryScreen,
          'Active trip': ShoppingScreen,
          'Household profile': ProfileScreen,
        };
        for (final destination in destinations.entries) {
          await _openHomeLink(tester, destination.key);
          expect(find.byType(destination.value), findsOneWidget);
          if (destination.value == PurchaseHistoryScreen) {
            await tester.tap(find.byType(ExpansionTile));
            await tester.pumpAndSettle();
            expect(find.text(p.name), findsOneWidget);
          } else if (destination.value == PantryScreen ||
              destination.value == ShoppingScreen) {
            expect(find.text(p.name), findsOneWidget);
          }
          expect(appRouter.canPop(), isTrue);
          appRouter.pop();
          await tester.pumpAndSettle();
          expect(find.byType(GroceryHomeScreen).hitTestable(), findsOneWidget);
          expect(app.read(activeTripProvider)?.id, tripId);
          expect(app.read(activeTripProvider)?.checkedCount, 1);
          expect(app.read(cartProvider).single.productId, p.id);
        }
      },
    );
  });
}
