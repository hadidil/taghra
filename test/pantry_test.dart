import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/pantry_persistence.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

final now = DateTime(2026, 11, 8, 12);

PantryItem entry({
  String id = 'chicken',
  StockLevel level = StockLevel.have,
  Quantity? quantity,
  DateTime? confirmedAt,
  DateTime? bestBefore,
  PantrySource source = PantrySource.manual,
}) => PantryItem(
  productId: id,
  level: level,
  quantity: quantity,
  confirmedAt: confirmedAt ?? now,
  source: source,
  bestBefore: bestBefore,
);

ProviderContainer openApp([LocalStore? store]) {
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('when pantry stock can be used', () {
    final kg = Quantity.of(1, Unit.kg);

    test('out and low are never used', () {
      expect(entry(level: StockLevel.out).use(now), PantryUse.outOfStock);
      expect(
        entry(level: StockLevel.low, quantity: kg).use(now),
        PantryUse.lowStock,
      );
    });

    test('have without an amount is not used', () {
      expect(entry().use(now), PantryUse.amountUnknown);
    });

    test('have with a fresh amount is usable', () {
      expect(entry(quantity: kg).use(now), PantryUse.usable);
      expect(entry(quantity: kg).isUsable(now), isTrue);
    });

    test('a confirmation older than 14 days is stale', () {
      final fourteen = entry(
        quantity: kg,
        confirmedAt: now.subtract(const Duration(days: 14)),
      );
      final fifteen = entry(
        quantity: kg,
        confirmedAt: now.subtract(const Duration(days: 15)),
      );
      expect(fourteen.use(now), PantryUse.usable);
      expect(fifteen.use(now), PantryUse.stale);
    });

    test(
      'best-before: the day itself is fine, the next day is expired',
      () async {
        final today = entry(quantity: kg, bestBefore: DateTime(2026, 11, 8));
        final yesterday = entry(
          quantity: kg,
          bestBefore: DateTime(2026, 11, 7),
        );
        expect(today.use(now), PantryUse.usable);
        expect(yesterday.use(now), PantryUse.expired);
      },
    );
  });

  group('pantryAdjustment', () {
    final low = Quantity.of(900, Unit.g);
    final high = Quantity.of(1.2, Unit.kg);

    PantryAdjustment? adjust(PantryItem? p) =>
        pantryAdjustment(rangeLow: low, rangeHigh: high, pantry: p, now: now);

    test('subtracts confirmed stock from both ends of the range', () {
      final a = adjust(entry(quantity: Quantity.of(500, Unit.g)))!;
      expect(a.netLow, Quantity.of(400, Unit.g));
      expect(a.netHigh, Quantity.of(700, Unit.g));
      expect(a.coversEstimate, isFalse);
      expect(a.coversLowEnd, isFalse);
    });

    test('stock can cover the low end but not the high end', () {
      final a = adjust(entry(quantity: Quantity.of(1, Unit.kg)))!;
      expect(a.netLow, Quantity.of(0, Unit.g));
      expect(a.netHigh, Quantity.of(200, Unit.g));
      expect(a.coversLowEnd, isTrue);
      expect(a.coversEstimate, isFalse);
    });

    test('stock can cover the whole estimate', () {
      final a = adjust(entry(quantity: Quantity.of(2, Unit.kg)))!;
      expect(a.coversEstimate, isTrue);
    });

    test('nothing is subtracted from unknown or unusable stock', () {
      expect(adjust(null), isNull);
      expect(adjust(entry()), isNull);
      expect(
        adjust(entry(level: StockLevel.low, quantity: Quantity.of(1, Unit.kg))),
        isNull,
      );
      expect(
        adjust(
          entry(
            quantity: Quantity.of(1, Unit.kg),
            confirmedAt: now.subtract(const Duration(days: 30)),
          ),
        ),
        isNull,
      );
      expect(
        adjust(
          entry(
            quantity: Quantity.of(1, Unit.kg),
            bestBefore: DateTime(2026, 11, 1),
          ),
        ),
        isNull,
      );
    });

    test('stock in a different kind of unit is never converted', () {
      expect(adjust(entry(quantity: Quantity.of(1, Unit.bulb))), isNull);
    });
  });

  group('pantry state', () {
    test('unknown stock is not in the pantry and is not zero', () {
      final app = openApp();
      expect(app.read(pantryProvider), isEmpty);
      expect(app.read(pantryProvider)['chicken'], isNull);
    });

    test('an entry survives a restart with every field', () async {
      final store = MemoryStore();
      openApp(store)
          .read(pantryProvider.notifier)
          .set(
            entry(
              quantity: Quantity.of(1.5, Unit.kg),
              bestBefore: DateTime(2026, 11, 20),
              source: PantrySource.shoppingTrip,
            ),
          );

      await Future<void>.delayed(Duration.zero);

      final saved = openApp(store).read(pantryProvider)['chicken']!;
      expect(saved.level, StockLevel.have);
      expect(saved.quantity, Quantity.of(1.5, Unit.kg));
      expect(saved.bestBefore, DateTime(2026, 11, 20));
      expect(saved.confirmedAt.isAtSameMomentAs(now), isTrue);
      expect(saved.source, PantrySource.shoppingTrip);
    });

    test('removing an entry makes the stock unknown again', () async {
      final store = MemoryStore();
      final app = openApp(store);
      final pantry = app.read(pantryProvider.notifier);
      pantry.set(entry(quantity: Quantity.of(1, Unit.kg)));
      pantry.remove('chicken');

      expect(app.read(pantryProvider), isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(openApp(store).read(pantryProvider), isEmpty);
    });

    test(
      're-confirming refreshes the date, but not for out of stock',
      () async {
        final app = openApp();
        final pantry = app.read(pantryProvider.notifier);
        final old = now.subtract(const Duration(days: 30));
        pantry.set(entry(quantity: Quantity.of(1, Unit.kg), confirmedAt: old));
        pantry.set(entry(id: 'eggs', level: StockLevel.out, confirmedAt: old));

        pantry.reconfirm('chicken', now);
        pantry.reconfirm('eggs', now);

        final state = app.read(pantryProvider);
        expect(state['chicken']!.confirmedAt.isAtSameMomentAs(now), isTrue);
        expect(state['chicken']!.isUsable(now), isTrue);
        expect(state['eggs']!.confirmedAt.isAtSameMomentAs(old), isTrue);
      },
    );
  });

  group('bad data never crashes', () {
    test('unreadable data starts empty', () async {
      final store = MemoryStore();
      await store.write(kPantryKey, '{oops');
      await Future<void>.delayed(Duration.zero);
      expect(openApp(store).read(pantryProvider), isEmpty);
    });

    test('bad entries are skipped and odd ones are normalised', () async {
      final store = MemoryStore();
      final good = <String, Object?>{
        'productId': 'eggs',
        'level': 'have',
        'quantity': {'amount': 12, 'dimension': 'each'},
        'confirmedAt': now.toUtc().toIso8601String(),
        'bestBefore': null,
        'source': 'manual',
      };
      await store.write(
        kPantryKey,
        jsonEncode([
          good,
          {...good, 'productId': 'milk', 'level': 'weird'},
          {
            ...good,
            'productId': 'rice',
            'quantity': {'amount': 0, 'dimension': 'mass'},
          },
          {...good, 'productId': 'ghost'},
          {...good, 'productId': 'bread', 'level': 'out'},
          {'bad': true},
        ]),
      );

      final pantry = openApp(store).read(pantryProvider);
      expect(pantry.keys.toSet(), {'eggs', 'bread'});
      expect(pantry['eggs']!.quantity, Quantity.of(12, Unit.each));
      // "out" never carries an amount, whatever was stored.
      expect(pantry['bread']!.quantity, isNull);
    });
  });

  group('recording purchases', () {
    test('buying adds confirmed stock with no guessed best-before', () {
      final app = openApp();
      app.read(pantryProvider.notifier).recordPurchases([
        ('chicken', Quantity.of(800, Unit.g)),
      ], now: now);

      final s = app.read(pantryProvider)['chicken']!;
      expect(s.level, StockLevel.have);
      expect(s.quantity, Quantity.of(800, Unit.g));
      expect(s.source, PantrySource.shoppingTrip);
      expect(s.bestBefore, isNull);
    });

    test('usable stock of the same kind is added to', () {
      final app = openApp();
      final pantry = app.read(pantryProvider.notifier);
      pantry.set(
        entry(
          quantity: Quantity.of(500, Unit.g),
          bestBefore: DateTime(2026, 11, 20),
        ),
      );
      pantry.recordPurchases([('chicken', Quantity.of(800, Unit.g))], now: now);

      final s = app.read(pantryProvider)['chicken']!;
      expect(s.quantity, Quantity.of(1300, Unit.g));
      expect(s.bestBefore, isNull);
    });

    test('stale stock is replaced, not added to', () {
      final app = openApp();
      final pantry = app.read(pantryProvider.notifier);
      pantry.set(
        entry(
          quantity: Quantity.of(500, Unit.g),
          confirmedAt: now.subtract(const Duration(days: 30)),
        ),
      );
      pantry.recordPurchases([('chicken', Quantity.of(800, Unit.g))], now: now);

      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(800, Unit.g),
      );
    });

    test('stock in another kind of unit is replaced, not converted', () {
      final app = openApp();
      final pantry = app.read(pantryProvider.notifier);
      pantry.set(entry(quantity: Quantity.of(2, Unit.each)));
      pantry.recordPurchases([('chicken', Quantity.of(800, Unit.g))], now: now);

      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(800, Unit.g),
      );
    });
  });

  group('finishing a trip', () {
    ProviderContainer tripWithThreeItems() {
      final app = openApp();
      app.read(cartProvider.notifier).addProducts([
        productById('chicken'),
        productById('eggs'),
        productById('bread'),
      ]);
      final trips = app.read(activeTripProvider.notifier);
      trips.start();
      trips.toggle('chicken');
      trips.updateLine(
        'chicken',
        (l) => l.copyWith(
          bought: Quantity.of(800, Unit.g),
          paid: Money.parse('32'),
        ),
      );
      trips.toggle('bread');
      trips.updateLine('bread', (l) => l.copyWith(substituteName: 'Baguette'));
      return app;
    }

    test('the pantry is left alone unless the person chose to add', () async {
      final app = tripWithThreeItems();
      await app
          .read(activeTripProvider.notifier)
          .finish(removeBoughtFromCart: false);

      expect(app.read(pantryProvider), isEmpty);
    });

    test('chosen: only ticked, non-substituted items are added', () async {
      final app = tripWithThreeItems();
      await app
          .read(activeTripProvider.notifier)
          .finish(removeBoughtFromCart: false, addToPantry: true);

      final pantry = app.read(pantryProvider);
      expect(pantry.keys.toSet(), {'chicken'});
      expect(pantry['chicken']!.quantity, Quantity.of(800, Unit.g));
      expect(pantry['chicken']!.level, StockLevel.have);
      expect(pantry['chicken']!.source, PantrySource.shoppingTrip);
    });
  });

  group('approving a pantry-adjusted quantity', () {
    test(
      'setQuantity applies it, marks it edited and keeps the range',
      () async {
        final app = openApp();
        final cart = app.read(cartProvider.notifier);
        cart.addProducts([productById('chicken')]);
        cart.setQuantity('chicken', Quantity.of(400, Unit.g));

        final i = app.read(cartProvider).single;
        expect(i.quantity, Quantity.of(400, Unit.g));
        expect(i.quantityEdited, isTrue);
        expect(i.rangeLow, Quantity.of(900, Unit.g));
      },
    );

    test('zero and mismatched units are ignored', () {
      final app = openApp();
      final cart = app.read(cartProvider.notifier);
      cart.addProducts([productById('chicken')]);
      cart.setQuantity('chicken', Quantity.of(0, Unit.g));
      cart.setQuantity('chicken', Quantity.of(2, Unit.each));

      final i = app.read(cartProvider).single;
      expect(i.quantity, Quantity.of(900, Unit.g));
      expect(i.quantityEdited, isFalse);
    });

    test('the pantry itself never changes the cart', () {
      final app = openApp();
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
      app
          .read(pantryProvider.notifier)
          .set(
            entry(
              quantity: Quantity.of(500, Unit.g),
              confirmedAt: DateTime.now(),
            ),
          );

      expect(app.read(cartProvider).single.quantity, Quantity.of(900, Unit.g));
    });
  });
}
