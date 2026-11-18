import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/persistence.dart';
import 'package:taghra/data/profile_persistence.dart';
import 'package:taghra/data/save_coordinator.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/budget_mode.dart';
import 'package:taghra/domain/budget_proposal.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/product.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';

final day = DateTime.utc(2026, 11, 18, 12);
Money mad(String value) => Money.parse(value);
Quantity g(int value) => Quantity.of(value, Unit.g);

PriceObservation quote(
  String productId,
  String amount, {
  String store = 'Test Souk',
  String city = 'Rabat',
  DateTime? date,
  Quantity? size,
  Unit? unit,
  bool? whole = false,
  PriceSource source = PriceSource.user,
  VerificationStatus status = VerificationStatus.userConfirmed,
  PriceConfidence? confidence,
  ShoppingSource? shoppingSource,
}) => PriceObservation(
  productId: productId,
  store: store,
  city: city,
  observedAt: date ?? day,
  price: PackPrice(
    price: mad(amount),
    packSize: size ?? g(1000),
    wholePacks: whole,
  ),
  source: source,
  verification: status,
  confidence: confidence,
  observedUnit: unit,
  shoppingSource: shoppingSource,
);

CartItem item(
  String id,
  Quantity amount, {
  ItemPriority priority = ItemPriority.flexible,
  bool edited = false,
}) => CartItem(
  productId: id,
  quantity: amount,
  priority: priority,
  quantityEdited: edited,
);

BudgetInputs input(
  List<CartItem> items,
  List<PriceObservation> observations, {
  HouseholdProfile profile = const HouseholdProfile(
    budget: Money.centimes(3500),
  ),
  String? city = 'Rabat',
  List<Product> extraProducts = const [],
  Map<String, ProductPreference> preferences = const {},
}) => BudgetInputs(
  items: items,
  observations: observations,
  profile: profile,
  city: city,
  products: {
    for (final p in [...kSeedProducts, ...extraProducts]) p.id: p,
  },
  preferences: preferences,
);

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

class InterruptSnapshot extends MemoryStore {
  bool interrupt = false;

  @override
  Future<void> write(String key, String value) async {
    if (key == snapshotKey && interrupt) {
      interrupt = false;
      throw const StorageFailure();
    }
    await super.write(key, value);
  }
}

void main() {
  test('new quotes use the current clock even while a budget screen is already open', () async {
    var current = day;
    final app = open(MemoryStore(), clock: () => current);
    app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    await app.read(priceCityProvider.notifier).set('Rabat');
    expect(app.read(budgetSummaryProvider).status, BudgetStatus.pending);
    current = day.add(const Duration(seconds: 30));
    await app
        .read(priceObservationsProvider.notifier)
        .add(quote('chicken', '26', date: current));
    expect(app.read(budgetSummaryProvider).plannedTotal, mad('23.40'));
    current = day.add(const Duration(days: 15));
    app.invalidate(planningTimeProvider);
    expect(
      app.read(budgetSummaryProvider).lines.single.grade,
      PriceGrade.stale,
    );
  });

  test('an alternative staple requires a saved buying preference and reliable evidence', () {
    const profile = HouseholdProfile(
      budgetMode: BudgetMode.minimize,
      restrictions: RestrictionsStatus.none,
    );
    final basket = [item('pasta', g(500))];
    final quotes = [quote('pasta', '40'), quote('rice', '24')];
    expect(
      input(
        basket,
        quotes,
        profile: profile,
      ).proposals(day).where((p) => p.kind == BudgetProposalKind.alternative),
      isEmpty,
    );
    final proposals = input(
      basket,
      quotes,
      profile: profile,
      preferences: {'rice': ProductPreference.buyRegularly},
    ).proposals(day);
    final choice = proposals.singleWhere(
      (p) => p.kind == BudgetProposalKind.alternative,
    );
    expect(choice.afterLine!.item.productId, 'rice');
    expect(choice.afterLine!.item.quantity, g(500));
    expect(choice.afterLine!.cost, mad('12'));
    expect(choice.reason, contains('same shopping quantity'));
  });

  test('loose and whole-pack arithmetic is exact at centime and quantity boundaries', () {
    final price = PackPrice(price: mad('3.50'), packSize: g(70));
    final sealed = PackPrice(
      price: mad('3.50'),
      packSize: g(70),
      wholePacks: true,
    );
    expect(price.costFor(g(100)), mad('5.00'));
    expect(sealed.costFor(g(100)), mad('7.00'));
    expect(sealed.purchaseQuantityFor(g(100)), g(140));
    expect(sealed.costFor(g(70)), mad('3.50'));
    expect(
      PackPrice(price: mad('0.05'), packSize: g(2)).costFor(g(1)),
      mad('0.03'),
    );
    expect(sealed.pricePer(Unit.kg), mad('50'));
    expect(
      () => sealed.costFor(Quantity.of(1, Unit.pack)),
      throwsA(isA<IncompatibleUnitsException>()),
    );
    final big = PackPrice(price: mad('10000000000'), packSize: g(1000));
    expect(
      big.costFor(Quantity.parse('1000000000', Unit.g)),
      mad('10000000000000000'),
    );
    expect(
      () => big.costFor(Quantity.parse('1000000000000', Unit.g)),
      throwsFormatException,
    );
    expect(() => Money.parse('92233720368547758.08'), throwsFormatException);
  });

  test('local evidence groups repeated observations and preserves independent named offers', () {
    final basket = input(
      [item('chicken', g(1000))],
      [
        quote(
          'chicken',
          '20',
          store: 'Souk A',
          date: day.subtract(const Duration(days: 3)),
          source: PriceSource.retailer,
          status: VerificationStatus.verified,
        ),
        quote('chicken', '39', store: 'Souk A'),
        quote('chicken', '30', store: 'Shop B'),
        quote('chicken', '8', store: 'Wrong city', city: 'Fès'),
        quote(
          'chicken',
          '5',
          store: 'Future',
          date: day.add(const Duration(seconds: 1)),
        ),
      ],
    );
    final total = basket.calculate(day);
    expect(total.status, BudgetStatus.variesByOffer);
    expect(total.observedLow, mad('30'));
    expect(total.observedHigh, mad('39'));
    expect(
      total.lines.single.offers.map((e) => e.cost),
      unorderedEquals([mad('30'), mad('39')]),
    );
  });

  test('verification, source preference and provenance remain distinct', () {
    final line = item('chicken', g(1000));
    final user = quote(
      'chicken',
      '22',
      store: 'Souk',
      shoppingSource: ShoppingSource.souk,
    );
    final hanout = quote(
      'chicken',
      '30',
      store: 'Hanout',
      shoppingSource: ShoppingSource.hanout,
    );
    final verified = quote(
      'chicken',
      '28',
      store: 'Retailer',
      source: PriceSource.retailer,
      status: VerificationStatus.verified,
    );
    final spoofed = quote(
      'chicken',
      '9',
      store: 'User',
      status: VerificationStatus.verified,
    );
    final profile = const HouseholdProfile(
      shoppingSource: ShoppingSource.hanout,
    );
    expect(
      input(
        [line],
        [user, hanout],
        profile: profile,
      ).calculate(day).plannedTotal,
      mad('30'),
    );
    final withRetailer = input(
      [line],
      [user, hanout, verified, spoofed],
      profile: profile,
    ).calculate(day);
    expect(withRetailer.plannedTotal, mad('28'));
    expect(withRetailer.lines.single.offers, hasLength(3));
    expect(verified.provenance, 'Verified retailer record');
    expect(user.provenance, contains('User-entered'));
    expect(spoofed.provenance, contains('Unverified'));
    expect(
      input([line], [spoofed]).calculate(day).status,
      BudgetStatus.pending,
    );
  });

  test('stale, future, wrong-city and incompatible evidence cannot count toward the cap', () {
    final lines = [
      item('chicken', g(900)),
      item('potatoes', g(1000)),
      item('tomatoes', g(1000)),
      item('onions', g(1000)),
      item('eggs', Quantity.of(6, Unit.each)),
      item('pasta', g(500)),
      item('tomato_paste', g(100)),
    ];
    final summary = input(lines, [
      quote('chicken', '20'),
      quote('potatoes', '6', date: day.subtract(const Duration(days: 15))),
      quote('tomatoes', '8', city: 'Salé'),
      quote('onions', '5', date: day.add(const Duration(days: 1))),
      quote('eggs', '9'),
      quote('pasta', '10', confidence: PriceConfidence.low),
      quote('tomato_paste', '3.50', size: g(70), whole: null),
    ]).calculate(day);
    expect(summary.status, BudgetStatus.pending);
    expect(summary.confirmedTotal, mad('18'));
    expect(summary.reportedTotal, mad('5'));
    expect(summary.unknownCount, 5);
    expect(summary.plannedTotal, isNull);
    expect(summary.lineFor('potatoes')!.grade, PriceGrade.stale);
    expect(summary.lineFor('tomatoes')!.reason, NoPriceReason.otherCityOnly);
    expect(summary.lineFor('onions')!.reason, NoPriceReason.futureObservation);
    expect(summary.lineFor('eggs')!.reason, NoPriceReason.incompatibleUnit);
    expect(summary.lineFor('tomato_paste')!.cost, isNull);
  });

  test('a known lower subtotal can establish over budget while incomplete coverage blocks within', () {
    final basket = [item('chicken', g(1000)), item('rice', g(1000))];
    expect(
      input(basket, [quote('chicken', '40')]).calculate(day).status,
      BudgetStatus.overBudget,
    );
    expect(
      input(basket, [quote('chicken', '30')]).calculate(day).status,
      BudgetStatus.pending,
    );
    expect(
      input(basket, [
        quote('chicken', '30'),
      ], city: null).calculate(day).estimatedCount,
      1,
    );
  });

  test(
    'budget modes reflect the recorded plan and keep fixed-limit claims scoped',
    () {
      final items = [item('chicken', g(1000), priority: ItemPriority.optional)];
      for (final mode in BudgetMode.values) {
        final plan = input(items, [
          quote('chicken', '40'),
        ], profile: HouseholdProfile(budget: mad('25'), budgetMode: mode));
        final summary = plan.calculate(day);
        expect(summary.mode, mode);
        expect(summary.plannedTotal, mad('40'));
        expect(
          summary.status,
          mode == BudgetMode.fixed
              ? BudgetStatus.overBudget
              : BudgetStatus.complete,
        );
        final kinds = plan.proposals(day).map((proposal) => proposal.kind);
        expect(kinds, contains(BudgetProposalKind.keep));
        expect(
          kinds.contains(BudgetProposalKind.raiseLimit),
          mode == BudgetMode.fixed,
        );
        expect(
          kinds.contains(BudgetProposalKind.reduceOptional),
          mode != BudgetMode.estimate,
        );
      }
    },
  );

  test('cheaper pack and optional adjustments use purchasable cost and protect manual and essential items', () {
    final quotes = [
      quote('tomato_paste', '3.50', size: g(70), whole: true, store: 'A'),
      quote(
        'tomato_paste',
        '4.00',
        size: g(100),
        whole: true,
        store: 'B',
        date: day.subtract(const Duration(hours: 1)),
      ),
    ];
    const profile = HouseholdProfile(
      budgetMode: BudgetMode.minimize,
      restrictions: RestrictionsStatus.none,
    );
    final optional = item(
      'tomato_paste',
      g(100),
      priority: ItemPriority.optional,
    );
    final plans = input([optional], quotes, profile: profile).proposals(day);
    final reduce = plans.singleWhere(
      (p) => p.kind == BudgetProposalKind.reduceOptional,
    );
    expect(reduce.beforeLine!.cost, mad('7'));
    expect(reduce.afterLine!.item.quantity, g(70));
    expect(reduce.afterLine!.cost, mad('3.50'));
    final pack = plans.singleWhere(
      (p) => p.kind == BudgetProposalKind.cheaperPack,
    );
    expect(pack.afterLine!.item.quantity, g(100));
    expect(pack.afterLine!.cost, mad('4'));
    expect(pack.after.plannedTotal, mad('4'));
    expect(pack.after.observedHigh, mad('4'));
    expect(pack.afterLine!.item.priceQuoteKey, quotes.last.key);

    final edited = optional.copyWith(quantityEdited: true);
    final protected = input([edited], quotes, profile: profile).proposals(day);
    expect(
      protected.where((p) => p.kind == BudgetProposalKind.reduceOptional),
      isEmpty,
    );
    expect(
      protected
          .singleWhere((p) => p.kind == BudgetProposalKind.cheaperPack)
          .afterLine!
          .item
          .quantity,
      g(100),
    );
    expect(
      input(
        [optional.copyWith(priority: ItemPriority.essential)],
        quotes,
        profile: profile,
      ).proposals(day).map((p) => p.kind),
      [BudgetProposalKind.keep],
    );
  });

  test('related variant proposal requires known contents, confirmed evidence and answered safety', () {
    final variant = Product(
      id: 'custom:test-paste',
      name: 'Test paste pack',
      categoryId: productById('tomato_paste').categoryId,
      defaultUnit: Unit.pack,
      form: ProductForm.sealedPack,
      isCustom: true,
      genericProductId: 'tomato_paste',
      packContents: g(60),
    );
    final other = Product(
      id: 'custom:unknown-paste',
      name: 'Unknown contents paste pack',
      categoryId: variant.categoryId,
      defaultUnit: Unit.pack,
      form: ProductForm.sealedPack,
      isCustom: true,
      genericProductId: 'tomato_paste',
    );
    const ready = HouseholdProfile(
      budgetMode: BudgetMode.minimize,
      restrictions: RestrictionsStatus.none,
    );
    final line = item('tomato_paste', g(100));
    final quotes = [
      quote('tomato_paste', '10', size: g(70), whole: true),
      quote(variant.id, '2', size: Quantity.of(1, Unit.pack), whole: true),
      quote(other.id, '1', size: Quantity.of(1, Unit.pack), whole: true),
    ];
    final proposals = input(
      [line],
      quotes,
      profile: ready,
      extraProducts: [variant, other],
    ).proposals(day);
    final alternative = proposals.singleWhere(
      (p) => p.kind == BudgetProposalKind.alternative,
    );
    expect(alternative.afterLine!.item.productId, variant.id);
    expect(alternative.afterLine!.item.quantity, Quantity.of(2, Unit.pack));
    expect(alternative.afterLine!.cost, mad('4'));
    final avoided = input(
      [line],
      quotes,
      profile: ready,
      extraProducts: [variant, other],
      preferences: {variant.id: ProductPreference.avoid},
    ).proposals(day);
    expect(
      avoided.where((p) => p.kind == BudgetProposalKind.alternative),
      isEmpty,
    );
    final unanswered = input(
      [line],
      quotes,
      profile: const HouseholdProfile(budgetMode: BudgetMode.minimize),
      extraProducts: [variant],
    ).proposals(day);
    expect(
      unanswered.where((p) => p.kind == BudgetProposalKind.alternative),
      isEmpty,
    );
  });

  test('provider validates new dates, units and amounts and keeps the chosen budget city', () async {
    final app = open(await JournaledStore.open(MemoryStore()));
    final prices = app.read(priceObservationsProvider.notifier);
    expect(() => prices.add(quote('chicken', '0')), throwsFormatException);
    expect(
      () => prices.add(
        quote('chicken', '5', date: day.add(const Duration(days: 1))),
      ),
      throwsFormatException,
    );
    expect(
      () => prices.add(quote('unknown-product', '5')),
      throwsFormatException,
    );
    expect(
      () => prices.add(quote('chicken', '5', size: Quantity.of(1, Unit.pack))),
      throwsFormatException,
    );
    expect(
      () => prices.add(quote('chicken', '5', unit: Unit.l)),
      throwsFormatException,
    );
    expect(
      await prices.add(quote('chicken', '23'), useCityForBudget: true),
      isTrue,
    );
    expect(await prices.add(quote('chicken', '18', city: 'Tanger')), isTrue);
    expect(app.read(priceCityProvider), 'Rabat');
    expect(app.read(priceObservationsProvider), hasLength(2));
  });

  test(
    'approval rechecks price freshness and manual edits before writing',
    () async {
      var now = day;
      final app = open(MemoryStore(), clock: () => now);
      final cart = app.read(cartProvider.notifier)
        ..addProducts([productById('chicken')]);
      cart.setPriority('chicken', ItemPriority.optional);
      await app
          .read(profileProvider.notifier)
          .saveWithCity(
            const HouseholdProfile(budgetMode: BudgetMode.minimize),
            'Rabat',
          );
      await app
          .read(priceObservationsProvider.notifier)
          .add(quote('chicken', '35'));
      final proposal = app
          .read(budgetProposalsProvider)
          .singleWhere((p) => p.kind == BudgetProposalKind.reduceOptional);
      final approve = app.read(approveBudgetProposalProvider);
      expect(app.read(cartProvider).single.quantity, g(900));
      now = day.add(const Duration(days: 15));
      expect(() => approve(proposal), throwsFormatException);
      now = day;
      cart.setQuantity('chicken', g(1100));
      expect(() => approve(proposal), throwsFormatException);
      expect(app.read(cartProvider).single.quantity, g(1100));
      await app.read(saveCoordinatorProvider).flush();
    },
  );

  test('approved evidence choice survives a journal retry and restart without changing an edited quantity', () async {
    final raw = InterruptSnapshot();
    final app = open(await JournaledStore.open(raw));
    final cart = app.read(cartProvider.notifier)
      ..addProducts([productById('chicken')]);
    cart.setQuantity('chicken', g(850));
    await app
        .read(profileProvider.notifier)
        .saveWithCity(
          const HouseholdProfile(budgetMode: BudgetMode.minimize),
          'Rabat',
        );
    final provider = app.read(priceObservationsProvider.notifier);
    final lower = quote(
      'chicken',
      '27',
      store: 'Earlier store',
      date: day.subtract(const Duration(hours: 1)),
    );
    await provider.add(lower);
    await provider.add(quote('chicken', '39', store: 'Recent store'));
    final proposal = app
        .read(budgetProposalsProvider)
        .singleWhere((p) => p.kind == BudgetProposalKind.cheaperOffer);
    expect(app.read(cartProvider).single.priceQuoteKey, isNull);
    raw.interrupt = true;
    expect(await app.read(approveBudgetProposalProvider)(proposal), isFalse);
    expect(app.read(cartProvider).single.priceQuoteKey, isNull);
    expect(await app.read(saveCoordinatorProvider).retry(), isTrue);
    final restarted = open(await JournaledStore.open(raw));
    final restored = restarted.read(cartProvider).single;
    expect(restored.priceQuoteKey, lower.key);
    expect(restored.quantity, g(850));
    expect(restored.quantityEdited, isTrue);
    expect(restarted.read(profileProvider).budgetMode, BudgetMode.minimize);
    expect(restarted.read(budgetSummaryProvider).plannedTotal, mad('22.95'));
  });

  test(
    'raise limit requires explicit approval and keeps the same cart',
    () async {
      final app = open(MemoryStore());
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
      await app
          .read(profileProvider.notifier)
          .saveWithCity(HouseholdProfile(budget: mad('20')), 'Rabat');
      await app
          .read(priceObservationsProvider.notifier)
          .add(quote('chicken', '40'));
      final proposal = app
          .read(budgetProposalsProvider)
          .singleWhere((p) => p.kind == BudgetProposalKind.raiseLimit);
      final before = app.read(cartProvider).single;
      expect(app.read(profileProvider).budget, mad('20'));
      expect(await app.read(approveBudgetProposalProvider)(proposal), isTrue);
      expect(app.read(profileProvider).budget, mad('36'));
      expect(app.read(cartProvider).single, same(before));
      expect(app.read(budgetSummaryProvider).status, BudgetStatus.withinBudget);
    },
  );

  test('legacy price basis and budget migrate without inventing total, and new provenance persists', () async {
    final raw = MemoryStore();
    await raw.write(
      kProfileKey,
      '{"householdSize":3,"budgetCentimes":25255,"completedSetup":true}',
    );
    await raw.write(kCityKey, 'Rabat');
    const old =
        '[{"productId":"chicken","priceCentimes":3500,"packSize":{"amount":1000,"dimension":"mass"},'
        '"store":"Test","city":"Rabat","observedAt":"2026-11-18T10:00:00.000Z","source":"user","verification":"userConfirmed"}]';
    await raw.write(kPricesKey, old);
    final app = open(await JournaledStore.open(raw));
    final cart = app.read(cartProvider.notifier)
      ..addProducts([productById('chicken')]);
    expect(app.read(profileProvider).budgetMode, BudgetMode.fixed);
    expect(app.read(profileProvider).budget, mad('252.55'));
    final legacy = app.read(budgetSummaryProvider);
    expect(legacy.lines.single.observation!.price.wholePacks, isNull);
    expect(legacy.status, BudgetStatus.pending);
    expect(legacy.plannedTotal, isNull);
    cart.setQuantity('chicken', g(1000));
    await app
        .read(priceObservationsProvider.notifier)
        .add(
          quote(
            'chicken',
            '42',
            unit: Unit.kg,
            shoppingSource: ShoppingSource.souk,
          ),
        );
    final restarted = open(await JournaledStore.open(raw));
    final chosen = restarted
        .read(budgetSummaryProvider)
        .lines
        .single
        .observation!;
    expect(chosen.referenceQuantity, '1 kg');
    expect(chosen.shoppingSource, ShoppingSource.souk);
    expect(chosen.confidence, PriceConfidence.medium);
    expect(chosen.source, PriceSource.user);
    expect(raw.read(kPricesKey), old);
  });

  test('planned evidence is snapshotted separately from confirmed spending, including after restart', () async {
    final raw = MemoryStore();
    final app = open(await JournaledStore.open(raw));
    app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    await app
        .read(profileProvider.notifier)
        .saveWithCity(
          const HouseholdProfile(budgetMode: BudgetMode.estimate),
          'Rabat',
        );
    await app
        .read(priceObservationsProvider.notifier)
        .add(quote('chicken', '40'));
    app.read(activeTripProvider.notifier).start();
    expect(app.read(activeTripProvider)!.plannedCost, mad('36'));
    await app.read(saveCoordinatorProvider).flush();

    final restarted = open(await JournaledStore.open(raw));
    final trip = restarted.read(activeTripProvider.notifier);
    expect(restarted.read(activeTripProvider)!.budgetMode, BudgetMode.estimate);
    trip.updateLine(
      'chicken',
      (line) => line.copyWith(checked: true, paid: mad('32')),
    );
    await trip.finish(removeBoughtFromCart: false);
    final finished = open(await JournaledStore.open(raw))
        .read(purchaseHistoryProvider)
        .single;
    expect(finished.plannedCost, mad('36'));
    expect(finished.spent, mad('32'));
    expect(finished.itemsWithoutPrice, 0);
  });
}
