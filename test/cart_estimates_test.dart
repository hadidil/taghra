import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/profile/profile_providers.dart';

ProviderContainer openApp([LocalStore? store]) {
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
  );
  addTearDown(container.dispose);
  return container;
}

CartItem itemOf(ProviderContainer app, String id) =>
    app.read(cartProvider).firstWhere((i) => i.productId == id);

void main() {
  test(
    'profile change refreshes suggestions but keeps edited quantities',
    () async {
      final app = openApp();
      final cart = app.read(cartProvider.notifier);
      cart.addProducts([productById('chicken'), productById('eggs')]);
      cart.increase('eggs'); // 13 eggs, edited by the user

      app
          .read(profileProvider.notifier)
          .save(const HouseholdProfile(householdSize: 4, completedSetup: true));
      await Future<void>.delayed(Duration.zero);

      final chicken = itemOf(app, 'chicken');
      expect(chicken.quantity, Quantity.of(900, Unit.g));
      expect(chicken.rangeLow, Quantity.of(1800, Unit.g));
      expect(chicken.rangeHigh, Quantity.of(2400, Unit.g));
      expect(chicken.quantityEdited, isFalse);

      final eggs = itemOf(app, 'eggs');
      expect(eggs.quantity, Quantity.of(13, Unit.each));
      expect(eggs.quantityEdited, isTrue);
      expect(eggs.rangeLow, Quantity.of(24, Unit.each));
    },
  );

  test('changing only the budget leaves quantities alone', () async {
    final app = openApp();
    app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    app
        .read(profileProvider.notifier)
        .save(const HouseholdProfile(completedSetup: true));
    await Future<void>.delayed(Duration.zero);

    expect(itemOf(app, 'chicken').quantity, Quantity.of(900, Unit.g));
  });

  test('products added later use the saved answers', () {
    final store = MemoryStore();
    saveProfile(
      store,
      const HouseholdProfile(householdSize: 3, completedSetup: true),
    );
    final app = openApp(store);
    app.read(cartProvider.notifier).addProducts([productById('eggs')]);

    expect(itemOf(app, 'eggs').quantity, Quantity.of(18, Unit.each));
  });

  test(
    'a cart saved earlier is refreshed with the current answers at load',
    () async {
      final store = MemoryStore();
      final first = openApp(store);
      final cart = first.read(cartProvider.notifier);
      cart.addProducts([productById('chicken'), productById('eggs')]);
      cart.increase('eggs'); // edited

      saveProfile(
        store,
        const HouseholdProfile(householdSize: 4, completedSetup: true),
      );

      await Future<void>.delayed(Duration.zero);

      final second = openApp(store);
      expect(itemOf(second, 'chicken').quantity, Quantity.of(900, Unit.g));
      expect(itemOf(second, 'chicken').rangeLow, Quantity.of(1800, Unit.g));
      expect(itemOf(second, 'eggs').quantity, Quantity.of(13, Unit.each));
      expect(itemOf(second, 'eggs').quantityEdited, isTrue);
    },
  );

  test(
    'products without an estimate stay unknown after a profile change',
    () async {
      final app = openApp();
      app.read(cartProvider.notifier).addProducts([productById('rice')]);
      app
          .read(profileProvider.notifier)
          .save(const HouseholdProfile(householdSize: 5, completedSetup: true));
      await Future<void>.delayed(Duration.zero);

      final rice = itemOf(app, 'rice');
      expect(rice.quantity, Quantity.of(1, Unit.kg));
      expect(rice.rangeLow, isNull);
    },
  );
}
