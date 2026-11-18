import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/essentials_catalog.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/purchase_completion.dart';
import 'package:taghra/data/quantity_rules.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/budget_mode.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/grocery_plan.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/quantity_engine.dart';
import 'package:taghra/domain/restrictions.dart';
import 'package:taghra/domain/shopping.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/shop/current_selection.dart';
import 'package:taghra/features/shop/grocery_plan_providers.dart';
import 'package:taghra/features/shop/selected_categories.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

final day = DateTime.utc(2026, 11, 18, 14);
const selections = (selectionOnly: true, purchaseId: null);
const returning = (selectionOnly: false, purchaseId: null);

Quantity g(int amount) => Quantity.of(amount, Unit.g);
Quantity each(int amount) => Quantity.of(amount, Unit.each);

ProviderContainer open(LocalStore store, {DateTime Function()? clock}) {
  final app = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      planningClockProvider.overrideWithValue(clock ?? () => day),
    ],
  );
  addTearDown(app.dispose);
  return app;
}

PantryItem stock(String id, Quantity? amount, {DateTime? date}) => PantryItem(
  productId: id,
  level: StockLevel.have,
  quantity: amount,
  confirmedAt: date ?? day,
  source: PantrySource.manual,
);

PurchaseItem bought(
  String id,
  Quantity amount, {
  String? substitute,
  Quantity? planned,
}) => PurchaseItem(
  productId: id,
  planned: planned ?? amount,
  bought: amount,
  substituteName: substitute,
);

Purchase receipt(String id, List<PurchaseItem> items, {int daysAgo = 1}) {
  final at = day.subtract(Duration(days: daysAgo));
  return Purchase(
    id: id,
    startedAt: at.subtract(const Duration(hours: 1)),
    completedAt: at,
    budget: const Money.centimes(35000),
    items: items,
    notBoughtProductIds: const [],
  );
}

List<GrocerySuggestion> plan({
  GroceryPlanRequest request = returning,
  Set<String> selected = const {},
  Map<String, ProductPreference> preferences = const {},
  List<Purchase> history = const [],
  Map<String, PantryItem> pantry = const {},
  List<CartItem> cart = const [],
  HouseholdProfile profile = const HouseholdProfile(),
}) {
  final inputs = EstimateInputs.fromProfile(profile);
  return proposeGroceries(
    catalog: kSeedProducts,
    profile: profile,
    selectedIds: selected,
    preferences: preferences,
    cart: cart,
    purchases: history,
    pantry: pantry,
    essentialRules: kEssentialRules,
    estimateFor: (id) => estimateFor(id, inputs),
    request: request,
    now: day,
  );
}

GroceryApproval approve(GrocerySuggestion suggestion, {Quantity? amount}) => (
  suggestion: suggestion,
  quantity: amount ?? suggestion.quantity!,
  unit: suggestion.product.defaultUnit,
  manuallySet: amount != null,
);

class InterruptSnapshot extends MemoryStore {
  bool fail = false;
  @override
  Future<void> write(String key, String value) async {
    if (key == snapshotKey && fail) {
      fail = false;
      throw const StorageFailure();
    }
    await super.write(key, value);
  }
}

void main() {
  test('first smart setup preserves unknown values and is durable without account data', () async {
    final raw = MemoryStore();
    final app = open(await JournaledStore.open(raw));
    expect(app.read(profileProvider).grocerySetup, isNull);
    expect(
      await app
          .read(profileProvider.notifier)
          .saveQuickSetup(
            size: 2,
            cadence: ShoppingCadence.weekly,
            restrictions: RestrictionsStatus.unanswered,
            rules: [],
            budget: null,
            city: '',
          ),
      isTrue,
    );
    final profile = open(await JournaledStore.open(raw)).read(profileProvider);
    expect(profile.grocerySetup, GrocerySetup.smart);
    expect(profile.completedSetup, isTrue);
    expect(profile.householdSize, 2);
    expect(profile.cadence, ShoppingCadence.weekly);
    expect(profile.restrictions, RestrictionsStatus.unanswered);
    expect(profile.mealsAtHome, isNull);
    expect(profile.budgetMode, BudgetMode.estimate);
  });

  test('legacy answers and city survive a manual start and subsequent budget edits', () async {
    final raw = MemoryStore();
    await saveProfile(
      raw,
      const HouseholdProfile(
        householdSize: 4,
        completedSetup: true,
        restrictions: RestrictionsStatus.none,
        budget: Money.centimes(42000),
      ),
    );
    final store = await JournaledStore.open(raw);
    final app = open(store);
    await app.read(priceCityProvider.notifier).set('Salé');
    await app.read(profileProvider.notifier).startManualShopping();
    final current = app.read(profileProvider);
    await app
        .read(profileProvider.notifier)
        .saveWithCity(
          current.withBudget(BudgetMode.minimize, current.budget),
          'Salé',
        );
    final reopened = open(await JournaledStore.open(raw));
    expect(reopened.read(profileProvider).grocerySetup, GrocerySetup.manual);
    expect(reopened.read(profileProvider).householdSize, 4);
    expect(
      reopened.read(profileProvider).restrictions,
      RestrictionsStatus.none,
    );
    expect(reopened.read(profileProvider).budget.centimes, 42000);
    expect(reopened.read(priceCityProvider), 'Salé');
  });

  test('explicit selections produce heuristic ranges and use only compatible confirmed pantry stock', () {
    final suggestions = plan(
      request: selections,
      selected: {'chicken', 'eggs', 'pasta', 'rice'},
      pantry: {
        'chicken': stock('chicken', Quantity.of(0.4, Unit.kg)),
        'eggs': stock('eggs', each(12)),
        'pasta': stock('pasta', Quantity.of(1, Unit.pack)),
        'rice': stock('rice', null),
      },
    );
    final byId = {for (final row in suggestions) row.product.id: row};
    expect(byId['chicken']!.quantity, g(500));
    expect(byId['chicken']!.estimate!.high, g(1200));
    expect(byId['chicken']!.usedPantry, isTrue);
    expect(byId['eggs']!.includedByDefault, isFalse);
    expect(byId['eggs']!.adjustment!.coversEstimate, isTrue);
    expect(byId['pasta']!.quantity, g(500));
    expect(byId['pasta']!.stockUse, PantryUse.incompatible);
    expect(byId['rice']!.quantity, isNull);
    expect(byId['rice']!.stockUse, PantryUse.amountUnknown);
  });

  test('returning suggestions use regular preferences or repeated purchases and omit occasional products', () {
    final household = kSeedProducts.firstWhere(
      (item) => item.categoryId == 'household',
    );
    final past = [
      bought('pasta', g(500)),
      bought('chicken', g(900)),
      bought('tomato_paste', g(70)),
      bought('rice', g(900)),
      bought('eggs', each(12), substitute: 'Other eggs'),
    ];
    final suggestions = plan(
      preferences: {
        'bread': ProductPreference.buyRegularly,
        'pasta': ProductPreference.buyOccasionally,
        household.id: ProductPreference.buyRegularly,
        'chicken': ProductPreference.avoid,
        'tomato_paste': ProductPreference.buyRegularly,
      },
      history: [
        receipt('a', [...past, bought('bananas', g(500))]),
        receipt('b', past, daysAgo: 6),
        receipt('old', [bought('bananas', g(400))], daysAgo: 100),
      ],
    );
    expect(
      suggestions.map((line) => line.product.id),
      unorderedEquals(['bread', 'rice']),
    );
    final rice = suggestions.singleWhere((line) => line.product.id == 'rice');
    expect(rice.quantity, g(900));
    expect(rice.source, contains('2 confirmed trips'));
    expect(rice.source, contains('Starting amount from a confirmed purchase'));
    expect(plan(), isEmpty);
  });

  test('explicit repeat uses a single saved trip and preserves safe quantity fallback', () {
    final history = [
      receipt('recent', [
        bought('rice', g(630), planned: g(900)),
        bought('chicken', g(900)),
        bought('tomato_paste', g(70)),
      ]),
    ];
    expect(plan(history: history), isEmpty);
    final suggestions = plan(
      request: (selectionOnly: false, purchaseId: 'recent'),
      history: history,
      selected: {'rice'},
      profile: const HouseholdProfile(
        householdSize: 4,
        cadence: ShoppingCadence.topUp,
      ),
    );
    final byId = {for (final row in suggestions) row.product.id: row};
    expect(byId.keys, unorderedEquals(['rice', 'chicken']));
    expect(byId['rice']!.quantity, g(630));
    expect(byId['chicken']!.quantity, g(900));
  });

  test('restriction matches are excluded from automatic suggestions but remain flagged when selected', () {
    const profile = HouseholdProfile(
      restrictions: RestrictionsStatus.hasRestrictions,
      foodRestrictions: [
        FoodRestriction.allergen(RestrictionKind.allergy, Allergen.egg),
      ],
    );
    expect(
      plan(
        profile: profile,
        preferences: {'eggs': ProductPreference.buyRegularly},
      ),
      isEmpty,
    );
    final explicit = plan(
      profile: profile,
      request: selections,
      selected: {'eggs'},
    ).single;
    expect(explicit.restrictionMatch, isTrue);
    expect(explicit.includedByDefault, isFalse);
  });

  test('approval appends to existing draft, consumes only the visible choices and preserves pantry', () async {
    final raw = MemoryStore();
    final app = open(await JournaledStore.open(raw));
    final cart = app.read(cartProvider.notifier)
      ..addProducts([productById('eggs')]);
    cart.setQuantity('eggs', each(15));
    app.read(selectedCategoriesProvider.notifier).toggle('proteins');
    app.read(currentSelectionProvider.notifier)
      ..toggle('chicken')
      ..toggle('bananas');
    await app.read(pantryProvider.notifier).set(stock('chicken', g(400)));
    final proposal = app.read(grocerySuggestionsProvider(selections)).single;
    expect(proposal.product.id, 'chicken');
    expect(app.read(cartProvider).single.quantity, each(15));
    expect(
      await app.read(approveGroceryPlanProvider)(selections, [
        approve(proposal),
      ]),
      isTrue,
    );
    final reopened = open(await JournaledStore.open(raw));
    final cartLines = reopened.read(cartProvider);
    expect(cartLines.map((line) => line.productId), ['eggs', 'chicken']);
    expect(cartLines.first.quantity, each(15));
    expect(cartLines.last.quantity, g(500));
    expect(cartLines.last.quantityEdited, isTrue);
    expect(cartLines.last.source, ItemSource.groceryPlan);
    expect(reopened.read(currentSelectionProvider), {'bananas'});
    expect(reopened.read(pantryProvider)['chicken']!.quantity, g(400));
    expect(reopened.read(budgetSummaryProvider).status, BudgetStatus.pending);
  });

  test('journal retry restores the exact proposal edit and leaves a single cart line', () async {
    final raw = InterruptSnapshot();
    final app = open(await JournaledStore.open(raw));
    app.read(currentSelectionProvider.notifier).toggle('rice');
    final suggestion = app.read(grocerySuggestionsProvider(selections)).single;
    expect(suggestion.quantity, isNull);
    await app.read(saveCoordinatorProvider).flush();
    raw.fail = true;
    expect(
      await app.read(approveGroceryPlanProvider)(selections, [
        approve(suggestion, amount: g(725)),
      ]),
      isFalse,
    );
    expect(app.read(cartProvider), isEmpty);
    expect(app.read(currentSelectionProvider), {'rice'});
    expect(await app.read(saveCoordinatorProvider).retry(), isTrue);
    final restarted = open(await JournaledStore.open(raw));
    expect(restarted.read(cartProvider).single.quantity, g(725));
    expect(restarted.read(currentSelectionProvider), isEmpty);
  });

  test(
    'approval rejects expired stock evidence and a product added since review',
    () async {
      var now = day;
      final app = open(MemoryStore(), clock: () => now);
      app.read(currentSelectionProvider.notifier).toggle('chicken');
      await app.read(pantryProvider.notifier).set(stock('chicken', g(400)));
      final old = app.read(grocerySuggestionsProvider(selections)).single;
      final action = app.read(approveGroceryPlanProvider);
      now = day.add(const Duration(days: 15));
      expect(() => action(selections, [approve(old)]), throwsFormatException);
      expect(app.read(cartProvider), isEmpty);
      now = day;
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
      expect(() => action(selections, [approve(old)]), throwsFormatException);
      expect(app.read(cartProvider).single.quantity, g(900));
      await app.read(saveCoordinatorProvider).flush();
    },
  );

  test('finish records actual payment once and applies only selected pantry transfers after restart', () async {
    final raw = MemoryStore();
    final app = open(await JournaledStore.open(raw));
    app.read(cartProvider.notifier).addProducts([
      productById('chicken'),
      productById('eggs'),
      productById('bananas'),
    ]);
    await app.read(pantryProvider.notifier).set(stock('chicken', g(200)));
    final trip = app.read(activeTripProvider.notifier)..start();
    trip.updateLine(
      'chicken',
      (line) => line.copyWith(
        checked: true,
        bought: g(750),
        paid: Money.parse('32.50'),
      ),
    );
    trip.updateLine('eggs', (line) => line.copyWith(checked: true));
    trip.updateLine(
      'bananas',
      (line) => line.copyWith(checked: true, substituteName: 'Apples'),
    );
    final transfers = previewTripPantry(
      app.read(activeTripProvider)!,
      app.read(pantryProvider),
      day,
    );
    expect(transfers.map((entry) => entry.productId), ['chicken', 'eggs']);
    expect(transfers.first.total, g(950));
    final first = trip.finish(
      removeBoughtFromCart: true,
      addToPantry: true,
      approvedTransfers: [transfers.first],
    );
    final second = trip.finish(
      removeBoughtFromCart: true,
      addToPantry: true,
      approvedTransfers: [transfers.first],
    );
    expect(identical(first, second), isTrue);
    expect((await first)!.spent, Money.parse('32.50'));
    final reopened = open(await JournaledStore.open(raw));
    expect(reopened.read(activeTripProvider), isNull);
    expect(reopened.read(purchaseHistoryProvider), hasLength(1));
    expect(reopened.read(pantryProvider).keys, {'chicken'});
    expect(reopened.read(pantryProvider)['chicken']!.quantity, g(950));
    expect(reopened.read(cartProvider).map((line) => line.productId), [
      'chicken',
      'bananas',
    ]);
  });
}
