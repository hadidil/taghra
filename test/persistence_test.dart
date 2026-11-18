import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/persistence.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/essential.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/essentials/essentials_providers.dart';
import 'package:taghra/features/shop/product_preferences.dart';
import 'package:taghra/features/shop/selected_categories.dart';

/// Simulates "closing and reopening the app" on the same stored data.
ProviderContainer openApp(LocalStore store) {
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('cart survives a restart, including edits and ranges', () async {
    final store = MemoryStore();
    final first = openApp(store);
    final cart = first.read(cartProvider.notifier);
    cart.addProducts([productById('chicken'), productById('eggs')]);
    cart.increase('chicken');
    cart.setPriority('eggs', ItemPriority.essential);

    await Future<void>.delayed(Duration.zero);

    final items = openApp(store).read(cartProvider);

    expect(items.map((i) => i.productId), ['chicken', 'eggs']);
    expect(items[0].quantity, Quantity.of(950, Unit.g));
    expect(items[0].quantityEdited, isTrue);
    expect(items[0].rangeHigh, Quantity.of(1.2, Unit.kg));
    expect(items[1].priority, ItemPriority.essential);
    expect(items[1].quantityEdited, isFalse);
  });

  test('removing an item is saved too', () async {
    final store = MemoryStore();
    final cart = openApp(store).read(cartProvider.notifier);
    cart.addProducts([productById('chicken'), productById('eggs')]);
    cart.remove('chicken');

    await Future<void>.delayed(Duration.zero);

    final items = openApp(store).read(cartProvider);
    expect(items.map((i) => i.productId), ['eggs']);
  });

  test('preferences keep unknown as unknown after a restart', () async {
    final store = MemoryStore();
    openApp(store)
        .read(productPreferencesProvider.notifier)
        .set('chicken', ProductPreference.buyRegularly);

    await Future<void>.delayed(Duration.zero);

    final prefs = openApp(store).read(productPreferencesProvider);
    expect(prefs['chicken'], ProductPreference.buyRegularly);
    expect(prefs['eggs'], isNull);
  });

  test(
    'selected categories and essentials answers survive a restart',
    () async {
      final store = MemoryStore();
      final first = openApp(store);
      first.read(selectedCategoriesProvider.notifier).toggle('proteins');
      first.read(cartProvider.notifier).addProducts([productById('chicken')]);
      await first
          .read(essentialDecisionsProvider.notifier)
          .set('garlic', EssentialDecision.haveIt);

      await Future<void>.delayed(Duration.zero);

      final second = openApp(store);
      expect(second.read(selectedCategoriesProvider), {'proteins'});
      expect(
        second
            .read(essentialSuggestionsProvider)
            .firstWhere((suggestion) => suggestion.productId == 'garlic')
            .decision,
        EssentialDecision.haveIt,
      );
    },
  );

  test('saved prices and city give the same budget after a restart', () async {
    final store = MemoryStore();
    final first = openApp(store);
    first.read(cartProvider.notifier).addProducts([productById('chicken')]);
    first.read(priceCityProvider.notifier).set('Casablanca');
    first
        .read(priceObservationsProvider.notifier)
        .add(
          PriceObservation(
            productId: 'chicken',
            price: PackPrice(
              price: Money.parse('40'),
              packSize: Quantity.of(1, Unit.kg),
            ),
            store: 'Test store',
            city: 'Casablanca',
            observedAt: DateTime.now(),
            source: PriceSource.user,
            verification: VerificationStatus.userConfirmed,
          ),
        );

    await Future<void>.delayed(Duration.zero);

    final summary = openApp(store).read(budgetSummaryProvider);
    expect(summary.status, BudgetStatus.withinBudget);
    expect(summary.confirmedTotal, Money.parse('36'));
    expect(
      summary.lineFor('chicken')!.observation!.verification,
      VerificationStatus.userConfirmed,
    );
  });

  group('bad data never crashes', () {
    test('unreadable JSON starts empty', () async {
      final store = MemoryStore();
      await store.write(kCartKey, '{not json');
      await store.write(kProductPrefsKey, '###');
      await store.write(kCategoriesKey, '42');
      await store.write(kPricesKey, '[[[');

      final app = openApp(store);
      expect(app.read(cartProvider), isEmpty);
      expect(app.read(productPreferencesProvider), isEmpty);
      expect(app.read(selectedCategoriesProvider), isEmpty);
      expect(app.read(priceObservationsProvider), isEmpty);
    });

    test('one bad entry is skipped and the good ones are kept', () async {
      final store = MemoryStore();
      saveCart(store, [
        CartItem(productId: 'chicken', quantity: Quantity.of(900, Unit.g)),
      ]);
      final list = jsonDecode(store.read(kCartKey)!) as List;
      list.add({'bad': true});
      await store.write(kCartKey, jsonEncode(list));

      expect(loadCart(store).map((i) => i.productId), ['chicken']);
    });

    test(
      'unknown products are withheld while their original records are retained',
      () {
        final store = MemoryStore();
        saveCart(store, [
          CartItem(productId: 'ghost', quantity: Quantity.of(1, Unit.each)),
          CartItem(productId: 'eggs', quantity: Quantity.of(12, Unit.each)),
        ]);
        expect(loadCart(store).map((i) => i.productId), ['eggs']);
        expect(store.read(kCartKey), contains('ghost'));
        expect(store.corruptKeys, contains(kCartKey));
      },
    );
  });
}
