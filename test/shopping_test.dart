import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/data/shopping_persistence.dart';
import 'package:taghra/domain/shopping.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

ProviderContainer openApp([LocalStore? store]) {
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
  );
  addTearDown(container.dispose);
  return container;
}

ProviderContainer cartWith(List<String> ids, [LocalStore? store]) {
  final app = openApp(store);
  app.read(cartProvider.notifier).addProducts(ids.map(productById));
  return app;
}

List<String> cartIds(ProviderContainer app) =>
    app.read(cartProvider).map((i) => i.productId).toList();

void main() {
  group('starting a trip', () {
    test('a trip is a snapshot of the cart', () {
      final app = cartWith(['chicken', 'eggs']);
      app.read(activeTripProvider.notifier).start();

      final trip = app.read(activeTripProvider)!;
      expect(trip.lines.map((l) => l.productId), ['chicken', 'eggs']);
      expect(trip.lines[0].planned, Quantity.of(900, Unit.g));
      expect(trip.lines[0].bought, Quantity.of(900, Unit.g));
      expect(trip.checkedCount, 0);
      expect(trip.budget, Money.parse('350'));

      app.read(cartProvider.notifier).increase('chicken');
      expect(
        app.read(activeTripProvider)!.lines[0].planned,
        Quantity.of(900, Unit.g),
      );
    });

    test(
      'empty cart starts nothing and an active trip is never replaced',
      () async {
        final app = openApp();
        final trips = app.read(activeTripProvider.notifier);
        trips.start();
        expect(app.read(activeTripProvider), isNull);

        app.read(cartProvider.notifier).addProducts([productById('chicken')]);
        trips.start();
        trips.toggle('chicken');
        app.read(cartProvider.notifier).addProducts([productById('eggs')]);
        trips.start();

        final trip = app.read(activeTripProvider)!;
        expect(trip.lines.length, 1);
        expect(trip.lines.single.checked, isTrue);
      },
    );
  });

  group('lines and totals', () {
    test('spent counts only ticked lines with a price', () {
      final app = cartWith(['chicken', 'eggs', 'bread']);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.toggle('eggs');
      trips.updateLine('chicken', (l) => l.copyWith(paid: Money.parse('36')));
      trips.updateLine('bread', (l) => l.copyWith(paid: Money.parse('10')));

      final trip = app.read(activeTripProvider)!;
      expect(trip.checkedCount, 2);
      expect(trip.spent, Money.parse('36'));
      expect(trip.checkedWithoutPrice, 1);
      expect(trip.hasAnyPrice, isTrue);
    });

    test('partial, full and substituted lines are told apart', () {
      final planned = Quantity.of(900, Unit.g);
      final partial = TripLine(
        productId: 'chicken',
        planned: planned,
        bought: Quantity.of(500, Unit.g),
        checked: true,
      );
      expect(partial.isPartial, isTrue);
      expect(partial.isFullyBought, isFalse);

      final full = partial.copyWith(bought: planned);
      expect(full.isFullyBought, isTrue);
      expect(full.isPartial, isFalse);

      expect(
        partial.copyWith(bought: Quantity.of(1, Unit.kg)).isFullyBought,
        isTrue,
      );

      final substituted = full.copyWith(substituteName: 'Turkey');
      expect(substituted.isFullyBought, isFalse);
      expect(substituted.isPartial, isFalse);

      final unticked = full.copyWith(checked: false);
      expect(unticked.isFullyBought, isFalse);
      expect(unticked.isPartial, isFalse);
    });
  });

  group('finishing', () {
    test(
      'only ticked items are saved; only fully bought ones leave the cart',
      () async {
        final app = cartWith(['chicken', 'eggs', 'bread', 'pasta']);
        final trips = app.read(activeTripProvider.notifier);
        trips.start();
        trips.toggle('chicken');
        trips.toggle('eggs');
        trips.toggle('bread');
        trips.updateLine('chicken', (l) => l.copyWith(paid: Money.parse('36')));
        trips.updateLine(
          'eggs',
          (l) => l.copyWith(
            bought: Quantity.of(6, Unit.each),
            paid: Money.parse('9'),
          ),
        );
        trips.updateLine(
          'bread',
          (l) => l.copyWith(substituteName: 'Baguette', paid: Money.parse('5')),
        );

        final purchase = (await trips.finish(removeBoughtFromCart: true))!;

        expect(purchase.items.map((i) => i.productId), [
          'chicken',
          'eggs',
          'bread',
        ]);
        expect(purchase.notBoughtProductIds, ['pasta']);
        expect(purchase.spent, Money.parse('50'));
        expect(purchase.itemsWithoutPrice, 0);
        expect(purchase.items[1].bought, Quantity.of(6, Unit.each));
        expect(purchase.items[2].substituteName, 'Baguette');

        expect(app.read(activeTripProvider), isNull);
        expect(app.read(purchaseHistoryProvider).single.id, purchase.id);
        // Chicken was bought in full. Eggs partial, bread substituted and
        // pasta not bought all stay.
        expect(cartIds(app), ['eggs', 'bread', 'pasta']);
      },
    );

    test('the cart is left alone when the person chooses to keep it', () async {
      final app = cartWith(['chicken', 'eggs']);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      await trips.finish(removeBoughtFromCart: false);

      expect(cartIds(app), ['chicken', 'eggs']);
      expect(app.read(purchaseHistoryProvider).length, 1);
    });

    test('items without a price are unknown, never zero', () async {
      final app = cartWith(['chicken', 'eggs']);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.toggle('eggs');
      trips.updateLine('chicken', (l) => l.copyWith(paid: Money.parse('36')));

      final purchase = (await trips.finish(removeBoughtFromCart: false))!;
      expect(purchase.spent, Money.parse('36'));
      expect(purchase.itemsWithoutPrice, 1);
      expect(purchase.items[1].paid, isNull);
    });

    test('nothing ticked saves nothing and keeps the trip', () async {
      final app = cartWith(['chicken']);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();

      expect(await trips.finish(removeBoughtFromCart: true), isNull);
      expect(app.read(activeTripProvider), isNotNull);
      expect(app.read(purchaseHistoryProvider), isEmpty);
    });

    test('cancelling discards the trip but not the cart or history', () {
      final app = cartWith(['chicken']);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.cancel();

      expect(app.read(activeTripProvider), isNull);
      expect(cartIds(app), ['chicken']);
      expect(app.read(purchaseHistoryProvider), isEmpty);
    });
  });

  group('persistence', () {
    test('an active trip survives a restart with all edits', () async {
      final store = MemoryStore();
      final first = cartWith(['chicken', 'eggs'], store);
      final trips = first.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.updateLine(
        'chicken',
        (l) => l.copyWith(
          bought: Quantity.of(500, Unit.g),
          paid: Money.parse('20'),
          substituteName: 'Turkey',
        ),
      );

      await Future<void>.delayed(Duration.zero);

      final trip = openApp(store).read(activeTripProvider)!;
      final line = trip.lines.first;

      expect(trip.lines.length, 2);
      expect(trip.budget, Money.parse('350'));
      expect(line.checked, isTrue);
      expect(line.planned, Quantity.of(900, Unit.g));
      expect(line.bought, Quantity.of(500, Unit.g));
      expect(line.paid, Money.parse('20'));
      expect(line.substituteName, 'Turkey');
      expect(trip.lines[1].checked, isFalse);
      expect(trip.lines[1].paid, isNull);
    });

    test('a finished trip survives a restart and the trip is gone', () async {
      final store = MemoryStore();
      final first = cartWith(['chicken', 'eggs'], store);
      final trips = first.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.updateLine('chicken', (l) => l.copyWith(paid: Money.parse('36')));
      await trips.finish(removeBoughtFromCart: true);

      await Future<void>.delayed(Duration.zero);

      final second = openApp(store);
      expect(second.read(activeTripProvider), isNull);
      final purchase = second.read(purchaseHistoryProvider).single;
      expect(purchase.spent, Money.parse('36'));
      expect(purchase.items.single.productId, 'chicken');
      expect(purchase.notBoughtProductIds, ['eggs']);
      expect(cartIds(second), ['eggs']);
    });

    test('unreadable trip data starts without a trip', () async {
      final store = MemoryStore();
      await store.write(kActiveTripKey, '{oops');
      await store.write(kPurchasesKey, '###');

      final app = openApp(store);
      expect(app.read(activeTripProvider), isNull);
      expect(app.read(purchaseHistoryProvider), isEmpty);
    });

    test('one bad trip line is skipped and the good one is kept', () async {
      final store = MemoryStore();
      final app = cartWith(['chicken'], store);
      app.read(activeTripProvider.notifier).start();

      await Future<void>.delayed(Duration.zero);
      final json =
          jsonDecode(store.read(kActiveTripKey)!) as Map<String, dynamic>;
      (json['lines'] as List).add({'bad': true});
      await store.write(kActiveTripKey, jsonEncode(json));

      await Future<void>.delayed(Duration.zero);

      final trip = openApp(store).read(activeTripProvider)!;
      expect(trip.lines.map((l) => l.productId), ['chicken']);
    });
  });
}
