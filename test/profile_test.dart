import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

ProviderContainer openApp([LocalStore? store]) {
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store ?? MemoryStore())],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('defaults: everything unknown, budget 350, nothing set up', () {
    final app = openApp();
    final p = app.read(profileProvider);

    expect(p.householdSize, isNull);
    expect(p.mealsAtHome, isNull);
    expect(p.cadence, isNull);
    expect(p.restrictions, RestrictionsStatus.unanswered);
    expect(p.restrictionsNote, '');
    expect(p.completedSetup, isFalse);
    expect(p.budget, Money.parse('350'));
    expect(app.read(budgetAmountProvider), Money.parse('350'));
  });

  test('a saved profile survives a restart', () async {
    final store = MemoryStore();
    openApp(store)
        .read(profileProvider.notifier)
        .save(
          HouseholdProfile(
            householdSize: 3,
            budget: Money.parse('420.50'),
            mealsAtHome: MealsAtHome.some,
            cadence: ShoppingCadence.topUp,
            restrictions: RestrictionsStatus.hasRestrictions,
            restrictionsNote: 'peanuts',
            completedSetup: true,
          ),
        );

    await Future<void>.delayed(Duration.zero);

    final p = openApp(store).read(profileProvider);
    expect(p.householdSize, 3);
    expect(p.budget, Money.parse('420.50'));
    expect(p.mealsAtHome, MealsAtHome.some);
    expect(p.cadence, ShoppingCadence.topUp);
    expect(p.restrictions, RestrictionsStatus.hasRestrictions);
    expect(p.restrictionsNote, 'peanuts');
    expect(p.completedSetup, isTrue);
  });

  test('the budget everywhere follows the profile', () {
    final app = openApp();
    app
        .read(profileProvider.notifier)
        .save(
          HouseholdProfile(budget: Money.parse('500'), completedSetup: true),
        );

    expect(app.read(budgetAmountProvider), Money.parse('500'));
    expect(app.read(budgetSummaryProvider).budget, Money.parse('500'));

    app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    app.read(activeTripProvider.notifier).start();
    expect(app.read(activeTripProvider)!.budget, Money.parse('500'));
  });

  test('skipped questions stay unknown, never "none"', () async {
    final store = MemoryStore();
    openApp(store)
        .read(profileProvider.notifier)
        .save(const HouseholdProfile(householdSize: 2, completedSetup: true));

    await Future<void>.delayed(Duration.zero);

    final p = openApp(store).read(profileProvider);
    expect(p.householdSize, 2);
    expect(p.restrictions, RestrictionsStatus.unanswered);
    expect(p.mealsAtHome, isNull);
    expect(p.cadence, isNull);
  });

  group('bad data never crashes', () {
    test('unreadable JSON gives the defaults', () async {
      final store = MemoryStore();
      await store.write(kProfileKey, '{not json');

      await Future<void>.delayed(Duration.zero);

      final p = openApp(store).read(profileProvider);
      expect(p.householdSize, isNull);
      expect(p.budget, Money.parse('350'));
      expect(p.restrictions, RestrictionsStatus.unanswered);
    });

    test('out-of-range and unknown values fall back safely', () async {
      final store = MemoryStore();
      await store.write(
        kProfileKey,
        jsonEncode({
          'householdSize': 99,
          'budgetCentimes': 0,
          'mealsAtHome': 'weird',
          'cadence': 7,
          'restrictions': 'maybe',
          'restrictionsNote': 42,
          'completedSetup': true,
        }),
      );

      await Future<void>.delayed(Duration.zero);

      final p = openApp(store).read(profileProvider);
      expect(p.householdSize, isNull);
      expect(p.budget, Money.parse('350'));
      expect(p.mealsAtHome, isNull);
      expect(p.cadence, isNull);
      expect(p.restrictions, RestrictionsStatus.unanswered);
      expect(p.restrictionsNote, '');
      expect(p.completedSetup, isTrue);
    });
  });
}
