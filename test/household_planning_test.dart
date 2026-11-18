import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/essential_review_persistence.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/pantry_persistence.dart';
import 'package:taghra/data/persistence.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/quantity_rules.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/essential.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/pantry_proposal.dart';
import 'package:taghra/domain/product.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/quantity_engine.dart';
import 'package:taghra/domain/restrictions.dart';
import 'package:taghra/domain/shopping.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/essentials/essentials_providers.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/shop/product_preferences.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

final start = DateTime.utc(2026, 11, 18, 10);

class InterruptedSnapshotStore extends MemoryStore {
  bool failNextSnapshot = false;

  @override
  Future<void> write(String key, String value) async {
    if (key == snapshotKey && failNextSnapshot) {
      failNextSnapshot = false;
      throw const StorageFailure();
    }
    await super.write(key, value);
  }
}

ProviderContainer open(LocalStore store, {DateTime Function()? clock}) {
  final app = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      planningClockProvider.overrideWithValue(clock ?? () => start),
    ],
  );
  addTearDown(app.dispose);
  return app;
}

CartItem line(ProviderContainer app, String id) =>
    app.read(cartProvider).singleWhere((item) => item.productId == id);

EssentialSuggestion? suggestion(ProviderContainer app, String id) => app
    .read(essentialSuggestionsProvider)
    .where((entry) => entry.productId == id)
    .firstOrNull;

PantryItem stock(
  String id,
  Quantity? quantity, {
  DateTime? at,
  DateTime? bestBefore,
  StockLevel level = StockLevel.have,
}) => PantryItem(
  productId: id,
  quantity: quantity,
  confirmedAt: at ?? start,
  source: PantrySource.manual,
  bestBefore: bestBefore,
  level: level,
);

Purchase purchase(
  String id,
  DateTime at, {
  String? substitute,
  Quantity? bought,
}) => Purchase(
  id: id,
  startedAt: at.subtract(const Duration(hours: 1)),
  completedAt: at,
  budget: const Money.centimes(35000),
  items: [
    PurchaseItem(
      productId: 'garlic',
      planned: Quantity.of(1, Unit.bulb),
      bought: bought ?? Quantity.of(1, Unit.bulb),
      substituteName: substitute,
    ),
  ],
  notBoughtProductIds: const [],
);

void main() {
  test('profile and city publish together on retry after an interrupted journal write', () async {
    final raw = InterruptedSnapshotStore();
    await raw.write(kCityKey, 'Rabat');
    final app = open(await JournaledStore.open(raw));
    expect(app.read(priceCityProvider), 'Rabat');
    raw.failNextSnapshot = true;
    final profile = app.read(profileProvider.notifier);
    expect(
      await profile.saveWithCity(
        const HouseholdProfile(householdSize: 4),
        'Salé',
      ),
      isFalse,
    );
    expect(app.read(profileProvider).householdSize, isNull);
    expect(app.read(priceCityProvider), 'Rabat');
    expect(raw.read(journalKey), isNotNull);
    expect(await app.read(saveCoordinatorProvider).retry(), isTrue);
    expect(app.read(profileProvider).householdSize, 4);
    expect(app.read(priceCityProvider), 'Salé');
    final restarted = open(await JournaledStore.open(raw));
    expect(restarted.read(profileProvider).householdSize, 4);
    expect(restarted.read(priceCityProvider), 'Salé');
  });

  test('conflicting pantry records preserve original bytes and leave stock unknown', () async {
    final raw = MemoryStore();
    final first = encodePantry({
      'chicken': stock('chicken', Quantity.of(2, Unit.kg)),
    });
    final second = encodePantry({
      'chicken': stock('chicken', Quantity.of(3, Unit.kg)),
    });
    final duplicate =
        '${first.substring(0, first.length - 1)},${second.substring(1)}';
    await raw.write(kPantryKey, duplicate);
    final store = await JournaledStore.open(raw);
    final app = open(store);
    expect(app.read(pantryProvider), isEmpty);
    expect(store.corruptKeys, contains(kPantryKey));
    expect(raw.read(kPantryKey), duplicate);
  });

  test('roster, meal coverage, shopping cycle and product frequency scale supported ranges', () {
    const profile = HouseholdProfile(
      members: [
        HouseholdMember(id: 'a', role: MemberRole.adult),
        HouseholdMember(id: 'b', role: MemberRole.adult),
        HouseholdMember(id: 'c', role: MemberRole.child),
        HouseholdMember(id: 'd'),
      ],
      rosterComplete: true,
      mealsAtHome: MealsAtHome.some,
      shoppingFrequency: ShoppingFrequency.twiceWeekly,
      consumption: {'chicken': ConsumptionFrequency.weekly},
    );
    final inputs = EstimateInputs.fromProfile(profile);
    expect(inputs.householdSize, 4);
    final chicken = estimateFor('chicken', inputs)!;
    expect(chicken.low, Quantity.of(350, Unit.g));
    expect(chicken.high, Quantity.of(450, Unit.g));
    expect(chicken.confidence, EstimateConfidence.medium);
    expect(chicken.explanation, contains('Twice a week'));
    expect(chicken.explanation, contains('50%'));
    expect(chicken.preferredQuantity(ItemPriority.essential), chicken.high);
    expect(chicken.preferredQuantity(ItemPriority.optional), chicken.low);
    expect(estimateFor('eggs', inputs)!.confidence, EstimateConfidence.low);
    expect(estimateFor('rice', inputs), isNull);
    expect(estimateFor('tomato_paste', inputs)!.high, Quantity.of(140, Unit.g));
    expect(
      const HouseholdProfile(members: [HouseholdMember(id: 'a')])
          .planningHouseholdSize,
      isNull,
    );
    expect(
      const HouseholdProfile(
        householdSize: 5,
        members: [HouseholdMember(id: 'a')],
        rosterComplete: true,
      ).planningHouseholdSize,
      5,
    );
  });

  test('profile refresh preserves actual amounts and requires approval for priority changes', () async {
    final app = open(MemoryStore());
    final cart = app.read(cartProvider.notifier);
    cart.addProducts([productById('chicken'), productById('eggs')]);
    cart.setQuantity('eggs', Quantity.of(7, Unit.each));
    cart.setPriority('chicken', ItemPriority.essential);
    final original = line(app, 'chicken');
    expect(
      await app
          .read(profileProvider.notifier)
          .saveWithCity(const HouseholdProfile(householdSize: 4), ' Rabat '),
      isTrue,
    );
    final preview = line(app, 'chicken');
    expect(preview.quantity, Quantity.of(900, Unit.g));
    expect(preview.rangeHigh, Quantity.of(2400, Unit.g));
    expect(preview.revision, original.revision);
    expect(app.read(priceCityProvider), 'Rabat');
    expect(line(app, 'eggs').quantity, Quantity.of(7, Unit.each));
    expect(
      () => cart.approveEstimate(line(app, 'eggs'), Quantity.of(24, Unit.each)),
      throwsFormatException,
    );
    expect(await cart.approveEstimate(preview, preview.rangeHigh!), isTrue);
    expect(line(app, 'chicken').quantityEdited, isTrue);
    expect(line(app, 'chicken').quantity, Quantity.of(2400, Unit.g));
    await app
        .read(profileProvider.notifier)
        .save(const HouseholdProfile(householdSize: 1));
    expect(line(app, 'chicken').quantity, Quantity.of(2400, Unit.g));
    expect(line(app, 'chicken').rangeLow, Quantity.of(450, Unit.g));
  });

  group('pantry proposals', () {
    late ProviderContainer app;
    setUp(() {
      app = open(MemoryStore());
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    });

    PantryPlan plan(PantryItem? pantry, {DateTime? now}) => planWithPantry(
      item: line(app, 'chicken'),
      stock: pantry,
      now: now ?? start,
    );

    test('exact compatible stock deduction preserves inventory and avoids double application', () async {
      final pantry = stock('chicken', Quantity.of(0.4, Unit.kg));
      await app.read(pantryProvider.notifier).set(pantry);
      final preview = line(app, 'chicken');
      final proposed = plan(pantry);
      expect(proposed.adjustment!.netLow, Quantity.of(500, Unit.g));
      expect(proposed.adjustment!.netHigh, Quantity.of(800, Unit.g));
      expect(preview.quantity, Quantity.of(900, Unit.g));
      expect(
        await app
            .read(cartProvider.notifier)
            .approvePantry(preview, pantry, proposed.target!),
        isTrue,
      );
      expect(line(app, 'chicken').quantity, Quantity.of(500, Unit.g));
      expect(line(app, 'chicken').quantityEdited, isTrue);
      expect(plan(pantry).target, isNull);
      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(400, Unit.g),
      );
    });

    test('partial coverage of the range allows a positive reviewed top-up', () {
      final proposed = plan(stock('chicken', Quantity.of(1, Unit.kg)));
      expect(proposed.adjustment!.coversLowEnd, isTrue);
      expect(proposed.adjustment!.coversEstimate, isFalse);
      expect(proposed.target, Quantity.of(200, Unit.g));
    });

    test('unknown, stale, future, expired, low and incompatible stock cannot deduct', () {
      final amount = Quantity.of(1, Unit.kg);
      final cases = <(PantryItem?, PantryUse)>[
        (null, PantryUse.unrecorded),
        (stock('egg', amount), PantryUse.unrecorded),
        (stock('chicken', null), PantryUse.amountUnknown),
        (
          stock(
            'chicken',
            amount,
            at: start.subtract(const Duration(days: 15)),
          ),
          PantryUse.stale,
        ),
        (
          stock('chicken', amount, at: start.add(const Duration(seconds: 1))),
          PantryUse.stale,
        ),
        (
          stock(
            'chicken',
            amount,
            bestBefore: start.subtract(const Duration(days: 1)),
          ),
          PantryUse.expired,
        ),
        (stock('chicken', amount, level: StockLevel.low), PantryUse.lowStock),
        (stock('chicken', Quantity.of(3, Unit.pack)), PantryUse.incompatible),
      ];
      for (final (entry, use) in cases) {
        final proposal = plan(entry);
        expect(proposal.use, use);
        expect(proposal.adjustment, isNull);
        expect(proposal.target, isNull);
      }
    });

    test(
      'approval rechecks freshness and changes in the stored amount',
      () async {
        final moving = open(
          MemoryStore(),
          clock: () => start.add(const Duration(days: 15)),
        );
        final cart = moving.read(cartProvider.notifier);
        cart.addProducts([productById('chicken')]);
        final old = stock('chicken', Quantity.of(2, Unit.kg));
        await moving.read(pantryProvider.notifier).set(old);
        final preview = line(moving, 'chicken');
        final full = planWithPantry(item: preview, stock: old, now: start);
        expect(full.target!.amount, 0);
        expect(
          () => cart.approvePantry(preview, old, full.target!),
          throwsFormatException,
        );
        expect(moving.read(cartProvider), hasLength(1));
        await app
            .read(pantryProvider.notifier)
            .set(stock('chicken', Quantity.of(1, Unit.kg)));
        expect(
          () => app
              .read(cartProvider.notifier)
              .approvePantry(line(app, 'chicken'), old, full.target!),
          throwsFormatException,
        );
      },
    );
  });

  group('essentials', () {
    late MemoryStore raw;
    late ProviderContainer app;
    late DateTime now;
    setUp(() async {
      raw = MemoryStore();
      now = start;
      app = open(await JournaledStore.open(raw), clock: () => now);
      app.read(cartProvider.notifier).addProducts([productById('pasta')]);
    });

    test('eligible unknown preferences, explicit avoids and confirmed stock remain distinct', () async {
      expect(suggestion(app, 'garlic')!.pending, isTrue);
      app
          .read(productPreferencesProvider.notifier)
          .set('garlic', ProductPreference.avoid);
      expect(suggestion(app, 'garlic'), isNull);
      expect(
        () => app.read(essentialDecisionsProvider.notifier).add('garlic'),
        throwsFormatException,
      );
      await app
          .read(pantryProvider.notifier)
          .set(stock('tomato_paste', Quantity.of(140, Unit.g)));
      expect(suggestion(app, 'tomato_paste')!.stocked, isTrue);
      expect(suggestion(app, 'tomato_paste')!.pending, isFalse);
      await app.read(pantryProvider.notifier).set(stock('tomato_paste', null));
      expect(suggestion(app, 'tomato_paste')!.pending, isTrue);
      expect(suggestion(app, 'tomato_paste')!.stock, PantryUse.amountUnknown);
      expect(app.read(cartProvider).map((item) => item.productId), ['pasta']);
    });

    test(
      'Not needed survives edits and restart but a new related cart reopens it',
      () async {
        final cart = app.read(cartProvider.notifier);
        final decisions = app.read(essentialDecisionsProvider.notifier);
        expect(
          await decisions.set('garlic', EssentialDecision.notNeeded),
          isTrue,
        );
        cart.increase('pasta');
        await app.read(saveCoordinatorProvider).flush();
        expect(
          suggestion(app, 'garlic')!.decision,
          EssentialDecision.notNeeded,
        );
        final reopened = open(await JournaledStore.open(raw), clock: () => now);
        expect(
          suggestion(reopened, 'garlic')!.decision,
          EssentialDecision.notNeeded,
        );
        reopened.read(cartProvider.notifier)
          ..remove('pasta')
          ..addProducts([productById('pasta')]);
        expect(suggestion(reopened, 'garlic')!.pending, isTrue);
        await reopened.read(saveCoordinatorProvider).flush();
      },
    );

    test('Not needed reopens on the next confirmed trip or when its window expires', () async {
      final decisions = app.read(essentialDecisionsProvider.notifier);
      await decisions.set('garlic', EssentialDecision.notNeeded);
      now = start.add(const Duration(hours: 2));
      app.invalidate(planningTimeProvider);
      app.read(purchaseHistoryProvider.notifier).add(purchase('new-trip', now));
      expect(suggestion(app, 'garlic')!.pending, isTrue);
      await decisions.set('garlic', EssentialDecision.notNeeded);
      now = now.add(const Duration(days: 7));
      app.invalidate(planningTimeProvider);
      expect(suggestion(app, 'garlic')!.pending, isTrue);
    });

    test(
      'Have it is qualitative and newer pantry confirmation takes precedence',
      () async {
        final decisions = app.read(essentialDecisionsProvider.notifier);
        await decisions.set('garlic', EssentialDecision.haveIt);
        expect(app.read(pantryProvider), isEmpty);
        expect(suggestion(app, 'garlic')!.decision, EssentialDecision.haveIt);
        now = start.add(const Duration(hours: 1));
        app.invalidate(planningTimeProvider);
        await app
            .read(pantryProvider.notifier)
            .set(stock('garlic', null, at: now, level: StockLevel.out));
        expect(suggestion(app, 'garlic')!.pending, isTrue);
        expect(suggestion(app, 'garlic')!.stock, PantryUse.outOfStock);
      },
    );

    test('Remind later persists for one day and adding is a separate explicit action', () async {
      final decisions = app.read(essentialDecisionsProvider.notifier);
      await decisions.set('garlic', EssentialDecision.remindLater);
      final reopened = open(await JournaledStore.open(raw), clock: () => now);
      expect(
        suggestion(reopened, 'garlic')!.deferredUntil,
        start.add(const Duration(days: 1)),
      );
      expect(reopened.read(cartProvider), hasLength(1));
      now = start.add(const Duration(days: 1));
      reopened.invalidate(planningTimeProvider);
      expect(suggestion(reopened, 'garlic')!.pending, isTrue);
      expect(
        await reopened.read(essentialDecisionsProvider.notifier).add('garlic'),
        isTrue,
      );
      expect(line(reopened, 'garlic').source, ItemSource.essentialsCheck);
      expect(suggestion(reopened, 'garlic'), isNull);
      final restarted = open(await JournaledStore.open(raw), clock: () => now);
      expect(line(restarted, 'garlic').quantity, Quantity.of(1, Unit.bulb));
    });

    test('history requires repeated compatible exact purchases and never creates stock', () async {
      final history = app.read(purchaseHistoryProvider.notifier);
      history.add(purchase('same', start.subtract(const Duration(days: 2))));
      history.add(purchase('same', start.subtract(const Duration(days: 2))));
      history.add(purchase('sub', start, substitute: 'Shallot'));
      history.add(purchase('future', start.add(const Duration(days: 1))));
      history.add(
        purchase('incompatible', start, bought: Quantity.of(1, Unit.kg)),
      );
      expect(suggestion(app, 'garlic')!.purchaseCount, 0);
      history.add(purchase('second', start.subtract(const Duration(days: 1))));
      expect(suggestion(app, 'garlic')!.purchaseCount, 2);
      expect(suggestion(app, 'garlic')!.stock, PantryUse.unrecorded);
      expect(suggestion(app, 'garlic')!.pending, isTrue);
      await app.read(saveCoordinatorProvider).flush();
    });

    test('recorded household habit can surface relevant low stock without a cart pairing', () async {
      app.read(cartProvider.notifier)
        ..remove('pasta')
        ..addProducts([productById('bananas')]);
      expect(suggestion(app, 'garlic'), isNull);
      await app
          .read(pantryProvider.notifier)
          .set(stock('garlic', null, level: StockLevel.low));
      expect(suggestion(app, 'garlic'), isNull);
      await app
          .read(profileProvider.notifier)
          .save(
            const HouseholdProfile(
              consumption: {'garlic': ConsumptionFrequency.severalWeekly},
            ),
          );
      expect(suggestion(app, 'garlic')!.habit, 'Several times a week');
      expect(suggestion(app, 'garlic')!.pending, isTrue);
    });

    test('confirmed structured restriction excludes an automatic suggestion without blocking manual add', () async {
      await app
          .read(profileProvider.notifier)
          .save(
            const HouseholdProfile(
              members: [
                HouseholdMember(
                  id: 'child',
                  restrictions: RestrictionsStatus.hasRestrictions,
                  foodRestrictions: [
                    FoodRestriction.product(RestrictionKind.allergy, 'garlic'),
                  ],
                ),
              ],
            ),
          );
      expect(suggestion(app, 'garlic'), isNull);
      app.read(cartProvider.notifier).addProducts([productById('garlic')]);
      expect(line(app, 'garlic').quantity, Quantity.of(1, Unit.bulb));
      await app.read(saveCoordinatorProvider).flush();
    });
  });

  test('legacy storage restarts with original answers and keeps unscoped dismissals inactive', () async {
    final raw = MemoryStore();
    const oldProfile =
        '{"householdSize":3,"budgetCentimes":41000,"mealsAtHome":"some",'
        '"cadence":"weekly","restrictions":"hasRestrictions","restrictionsNote":"Original note","completedSetup":true}';
    const oldCart =
        '[{"productId":"pasta","quantity":{"amount":611,"dimension":"mass"},'
        '"priority":"flexible","source":"manual","quantityEdited":true}]';
    await raw.write(kProfileKey, oldProfile);
    await raw.write(kCityKey, 'Casablanca');
    await raw.write(kCartKey, oldCart);
    await raw.write(kEssentialDecisionsKey, '{"garlic":"notNeeded"}');
    final first = open(await JournaledStore.open(raw));
    final profile = first.read(profileProvider);
    expect(profile.householdSize, 3);
    expect(profile.mealsAtHome, MealsAtHome.some);
    expect(profile.cadence, ShoppingCadence.weekly);
    expect(profile.restrictionsNote, 'Original note');
    expect(profile.hasConfirmedRestrictions, isTrue);
    expect(profile.shoppingFrequency, isNull);
    expect(profile.shoppingSource, isNull);
    expect(first.read(priceCityProvider), 'Casablanca');
    expect(line(first, 'pasta').quantity, Quantity.of(611, Unit.g));
    expect(suggestion(first, 'garlic')!.pending, isTrue);

    expect(
      await first
          .read(profileProvider.notifier)
          .saveWithCity(
            const HouseholdProfile(
              shoppingFrequency: ShoppingFrequency.fortnightly,
              shoppingSource: ShoppingSource.hanout,
              members: [
                HouseholdMember(
                  id: 'm',
                  name: 'Nadia',
                  role: MemberRole.child,
                  restrictions: RestrictionsStatus.hasRestrictions,
                  foodRestrictions: [
                    FoodRestriction.allergen(
                      RestrictionKind.allergy,
                      Allergen.wheat,
                    ),
                  ],
                ),
              ],
              rosterComplete: true,
              restrictions: RestrictionsStatus.none,
              consumption: {'pasta': ConsumptionFrequency.occasional},
              restrictionsNote: 'Original note',
            ),
            'Salé',
          ),
      isTrue,
    );
    final reopened = open(await JournaledStore.open(raw));
    final saved = reopened.read(profileProvider);
    expect(saved.shoppingFrequency, ShoppingFrequency.fortnightly);
    expect(saved.shoppingSource, ShoppingSource.hanout);
    expect(saved.planningHouseholdSize, 1);
    expect(saved.members.single.role, MemberRole.child);
    expect(saved.activeRestrictions.single.member, 'Nadia');
    expect(saved.activeRestrictions.single.rule.allergen, Allergen.wheat);
    expect(saved.hasRestrictionMatch(productById('pasta')), isTrue);
    expect(saved.restrictions, RestrictionsStatus.none);
    expect(saved.hasUnansweredRestrictions, isFalse);
    expect(saved.consumption['pasta'], ConsumptionFrequency.occasional);
    expect(saved.restrictionsNote, 'Original note');
    expect(reopened.read(priceCityProvider), 'Salé');
    expect(line(reopened, 'pasta').quantity, Quantity.of(611, Unit.g));
    expect(raw.read(kProfileKey), oldProfile);
    expect(raw.read(kEssentialDecisionsKey), '{"garlic":"notNeeded"}');
    expect(loadEssentialReviews(raw), isEmpty);
  });

  test('member restrictions distinguish unknown, explicitly none and unverified matches', () {
    const none = HouseholdProfile(restrictions: RestrictionsStatus.none);
    expect(none.hasUnansweredRestrictions, isFalse);
    const member = HouseholdProfile(
      restrictions: RestrictionsStatus.none,
      members: [
        HouseholdMember(id: 'a'),
        HouseholdMember(
          id: 'b',
          restrictions: RestrictionsStatus.hasRestrictions,
          foodRestrictions: [
            FoodRestriction.allergen(RestrictionKind.allergy, Allergen.egg),
          ],
        ),
      ],
    );
    expect(member.hasUnansweredRestrictions, isTrue);
    expect(member.hasConfirmedRestrictions, isTrue);
    expect(member.hasRestrictionMatch(productById('eggs')), isTrue);
    expect(member.hasRestrictionMatch(productById('chicken')), isFalse);
    const variant = Product(
      id: 'custom:egg',
      name: 'Pack',
      categoryId: 'proteins',
      genericProductId: 'eggs',
      defaultUnit: Unit.pack,
      form: ProductForm.sealedPack,
    );
    expect(member.hasRestrictionMatch(variant), isTrue);
  });
}
