import '../core/money.dart';
import 'budget_mode.dart';
import 'cart_item.dart';
import 'price_observation.dart';
import 'product.dart';
import 'profile.dart';
import 'units.dart';

enum PriceGrade { confirmed, reported, stale, none }

enum NoPriceReason {
  noObservation,
  otherCityOnly,
  incompatibleUnit,
  invalidProduct,
  invalidObservation,
  futureObservation,
  selectedOfferUnavailable,
  amountTooLarge,
}

enum BudgetStatus { pending, withinBudget, overBudget, variesByOffer, complete }

class PricedOffer {
  const PricedOffer(this.observation, this.cost, this.purchasable);

  final PriceObservation observation;
  final Money cost;
  final Quantity purchasable;

  static PricedOffer? forQuantity(
    PriceObservation observation,
    Quantity wanted,
  ) {
    if (observation.price.wholePacks == null) return null;
    try {
      return PricedOffer(
        observation,
        observation.price.costFor(wanted),
        observation.price.purchaseQuantityFor(wanted),
      );
    } on FormatException {
      return null;
    } on IncompatibleUnitsException {
      return null;
    }
  }
}

class LineCost {
  const LineCost({
    required this.item,
    required this.grade,
    this.selected,
    this.observation,
    this.reason,
    this.offers = const [],
  });

  final CartItem item;
  final PriceGrade grade;
  final PricedOffer? selected;
  final PriceObservation? observation;
  final NoPriceReason? reason;

  /// Fresh and reliable alternatives for this exact product and quantity.
  final List<PricedOffer> offers;
  Money? get cost => selected?.cost;

  bool get needsPackReview =>
      grade == PriceGrade.confirmed &&
      selected != null &&
      selected!.purchasable != item.quantity;

  Iterable<Money> get eligibleCosts sync* {
    if (grade != PriceGrade.confirmed) return;
    if (item.priceQuoteKey != null) {
      yield cost!;
    } else {
      yield* offers.map((offer) => offer.cost);
    }
  }
}

class BudgetSummary {
  const BudgetSummary({
    required this.budget,
    required this.status,
    required this.lines,
    required this.confirmedTotal,
    required this.estimateTotal,
    required this.reportedTotal,
    required this.observedLow,
    required this.observedHigh,
    required this.maxAge,
    required this.mode,
    required this.totalOverflow,
  });

  final Money budget;
  final BudgetStatus status;
  final List<LineCost> lines;
  final Money confirmedTotal;

  /// Includes historical prices for existing callers. Use [reportedTotal] for a current estimate.
  final Money estimateTotal;
  final Money reportedTotal;
  final Money observedLow;
  final Money observedHigh;
  final Duration maxAge;
  final BudgetMode mode;
  final bool totalOverflow;
  int get confirmedCount =>
      lines.where((line) => line.grade == PriceGrade.confirmed).length;
  int get unknownCount => lines
      .where(
        (line) =>
            line.grade != PriceGrade.confirmed &&
            (line.grade != PriceGrade.reported || line.cost == null),
      )
      .length;
  int get estimatedCount => lines
      .where((line) => line.grade == PriceGrade.reported && line.cost != null)
      .length;
  bool get hasCompleteEvidence =>
      !totalOverflow && lines.isNotEmpty && confirmedCount == lines.length;
  Money? get plannedTotal => hasCompleteEvidence ? confirmedTotal : null;

  Money? get remaining =>
      mode == BudgetMode.fixed &&
          (status == BudgetStatus.withinBudget ||
              status == BudgetStatus.overBudget)
      ? budget - confirmedTotal
      : null;

  LineCost? lineFor(String productId) =>
      lines.where((line) => line.item.productId == productId).firstOrNull;
}

const kPriceMaxAge = Duration(days: 14);

BudgetSummary calculateBudget({
  required List<CartItem> items,
  required List<PriceObservation> observations,
  required Money budget,
  required DateTime now,
  String? city,
  Duration maxAge = kPriceMaxAge,
  Map<String, Product>? products,
  BudgetMode mode = BudgetMode.fixed,
  ShoppingSource? preferredSource,
}) {
  final normalizedCity = normalizeText(city ?? '');
  final byProduct = <String, List<PriceObservation>>{};
  for (final evidence in observations) {
    byProduct.putIfAbsent(evidence.productId, () => []).add(evidence);
  }
  final lines = [
    for (final item in items)
      _costLine(
        item,
        byProduct[item.productId] ?? const [],
        normalizedCity,
        now,
        maxAge,
        products,
        preferredSource,
      ),
  ];
  final confirmed = Money.sumExact(
    lines
        .where((line) => line.grade == PriceGrade.confirmed)
        .map((line) => line.cost!),
  );
  final estimate = Money.sumExact(lines.map((line) => line.cost).nonNulls);
  final reported = Money.sumExact(
    lines
        .where((line) => line.grade == PriceGrade.reported)
        .map((line) => line.cost)
        .nonNulls,
  );

  Money? bound({required bool lower}) => Money.sumExact(
    lines.map((line) {
      final ordered = line.eligibleCosts.toList()..sort();
      if (ordered.isEmpty) return Money.zero;
      return lower ? ordered.first : ordered.last;
    }),
  );
  final low = bound(lower: true);
  final high = bound(lower: false);
  final overflow =
      confirmed == null || reported == null || low == null || high == null;
  final complete =
      lines.isNotEmpty &&
      lines.every((line) => line.grade == PriceGrade.confirmed);
  final status = switch (mode) {
    _ when overflow => BudgetStatus.pending,
    BudgetMode.fixed when low > budget => BudgetStatus.overBudget,
    BudgetMode.fixed when complete && high.compareTo(budget) <= 0 =>
      BudgetStatus.withinBudget,
    BudgetMode.fixed when complete => BudgetStatus.variesByOffer,
    BudgetMode.minimize ||
    BudgetMode.estimate when complete => BudgetStatus.complete,
    _ => BudgetStatus.pending,
  };

  return BudgetSummary(
    budget: budget,
    status: status,
    lines: lines,
    confirmedTotal: confirmed ?? Money.zero,
    estimateTotal: estimate ?? Money.zero,
    reportedTotal: reported ?? Money.zero,
    observedLow: low ?? Money.zero,
    observedHigh: high ?? Money.zero,
    maxAge: maxAge,
    mode: mode,
    totalOverflow: overflow,
  );
}

LineCost _costLine(
  CartItem item,
  List<PriceObservation> observations,
  String city,
  DateTime now,
  Duration maxAge,
  Map<String, Product>? products,
  ShoppingSource? preferredSource,
) {
  LineCost none(NoPriceReason reason, {List<PricedOffer> offers = const []}) =>
      LineCost(
        item: item,
        grade: PriceGrade.none,
        reason: reason,
        offers: offers,
      );

  final product = products?[item.productId];
  if (item.quantity.amount <= 0 ||
      (products != null && product?.accepts(item.quantity) != true)) {
    return none(NoPriceReason.invalidProduct);
  }
  if (observations.isEmpty) return none(NoPriceReason.noObservation);
  final local = observations
      .where((o) => city.isEmpty || normalizeText(o.city) == city)
      .toList();
  if (local.isEmpty) return none(NoPriceReason.otherCityOnly);
  final compatible = local
      .where(
        (o) =>
            o.price.packSize.dimension == item.quantity.dimension &&
            (product == null || o.fitsProduct(product)),
      )
      .toList();
  if (compatible.isEmpty) return none(NoPriceReason.incompatibleUnit);
  final valid = compatible.where((o) => o.hasValidMetadata).toList();
  if (valid.isEmpty) return none(NoPriceReason.invalidObservation);
  final dated = valid.where((o) => !o.observedAt.isAfter(now)).toList();
  if (dated.isEmpty) return none(NoPriceReason.futureObservation);

  PriceGrade grade(PriceObservation o) {
    if (!o.isFresh(now, maxAge)) return PriceGrade.stale;
    if (city.isNotEmpty && o.isReliableSource && o.price.wholePacks != null) {
      return PriceGrade.confirmed;
    }
    return PriceGrade.reported;
  }

  int compare(PriceObservation a, PriceObservation b) {
    final byGrade = grade(a).index.compareTo(grade(b).index);
    if (byGrade != 0) return byGrade;
    final byBasis = (b.price.wholePacks == null ? 0 : 1).compareTo(
      a.price.wholePacks == null ? 0 : 1,
    );
    if (byBasis != 0) return byBasis;
    final byConfidence = b.confidence.index.compareTo(a.confidence.index);
    if (byConfidence != 0) return byConfidence;
    if (preferredSource != null) {
      final bySource = (b.shoppingSource == preferredSource ? 1 : 0).compareTo(
        a.shoppingSource == preferredSource ? 1 : 0,
      );
      if (bySource != 0) return bySource;
    }
    final byDate = b.observedAt.compareTo(a.observedAt);
    return byDate != 0 ? byDate : a.key.compareTo(b.key);
  }

  dated.sort(compare);
  final activeOffers = <Object, PricedOffer>{};
  for (final o in dated) {
    if (grade(o) != PriceGrade.confirmed) continue;
    final offer = PricedOffer.forQuantity(o, item.quantity);
    final prior = activeOffers[o.offerIdentity];
    if (offer != null &&
        (prior == null || o.observedAt.isAfter(prior.observation.observedAt))) {
      activeOffers[o.offerIdentity] = offer;
    }
  }
  final offers = activeOffers.values.toList()
    ..sort((a, b) => compare(a.observation, b.observation));
  final pin = item.priceQuoteKey;
  if (pin != null) {
    final selected = dated.where((o) => o.key == pin).firstOrNull;
    if (selected == null) {
      return none(NoPriceReason.selectedOfferUnavailable, offers: offers);
    }
    final current = activeOffers[selected.offerIdentity];
    if (current != null &&
        current.observation.key != pin &&
        grade(selected) == PriceGrade.confirmed) {
      return none(NoPriceReason.selectedOfferUnavailable, offers: offers);
    }
    final cost = PricedOffer.forQuantity(selected, item.quantity);
    if (grade(selected) == PriceGrade.confirmed && cost == null) {
      return none(NoPriceReason.amountTooLarge, offers: offers);
    }
    return LineCost(
      item: item,
      grade: grade(selected),
      selected: cost,
      observation: selected,
      offers: offers,
    );
  }
  final best = offers.firstOrNull;
  if (best != null) {
    return LineCost(
      item: item,
      grade: PriceGrade.confirmed,
      selected: best,
      observation: best.observation,
      offers: offers,
    );
  }
  final fallback = dated
      .where((o) => grade(o) != PriceGrade.confirmed)
      .firstOrNull;
  if (fallback == null) return none(NoPriceReason.amountTooLarge);
  return LineCost(
    item: item,
    grade: grade(fallback),
    observation: fallback,
    selected: PricedOffer.forQuantity(fallback, item.quantity),
  );
}
