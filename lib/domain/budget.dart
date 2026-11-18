import '../core/money.dart';
import 'cart_item.dart';
import 'price_observation.dart';
import 'product.dart';

/// confirmed: fresh, same city, verified or user-confirmed.
/// reported: fresh but unverified, or no city set.
/// stale: older than the freshness limit.
/// none: no usable price.
enum PriceGrade { confirmed, reported, stale, none }

enum NoPriceReason {
  noObservation,
  otherCityOnly,
  incompatibleUnit,
  invalidProduct,
}

enum BudgetStatus { pending, withinBudget, overBudget }

class LineCost {
  const LineCost({
    required this.item,
    required this.grade,
    this.cost,
    this.observation,
    this.reason,
  });

  final CartItem item;
  final PriceGrade grade;
  final Money? cost;
  final PriceObservation? observation;
  final NoPriceReason? reason;

  /// A whole-pack quote can change feasible purchase quantity, but never
  /// authorizes changing the user's cart or pantry amount by itself.
  bool get needsPackReview =>
      observation?.price.wholePacks == true &&
      observation!.price.purchaseQuantityFor(item.quantity) != item.quantity;
}

class BudgetSummary {
  const BudgetSummary({
    required this.budget,
    required this.status,
    required this.lines,
    required this.confirmedTotal,
    required this.estimateTotal,
    required this.maxAge,
  });

  final Money budget;
  final BudgetStatus status;
  final List<LineCost> lines;

  /// Sum of confirmed prices only.
  final Money confirmedTotal;

  /// Sum of every price we have, including stale and unconfirmed ones.
  /// Never present this as a full or verified total.
  final Money estimateTotal;

  final Duration maxAge;

  /// Null while the status is pending: no honest remaining amount exists.
  Money? get remaining =>
      status == BudgetStatus.pending ? null : budget - confirmedTotal;

  int get confirmedCount =>
      lines.where((l) => l.grade == PriceGrade.confirmed).length;

  LineCost? lineFor(String productId) {
    for (final l in lines) {
      if (l.item.productId == productId) return l;
    }
    return null;
  }
}

BudgetSummary calculateBudget({
  required List<CartItem> items,
  required List<PriceObservation> observations,
  required Money budget,
  required DateTime now,
  String? city,
  Duration maxAge = const Duration(days: 14),
  Map<String, Product>? products,
}) {
  final cityKey = city == null ? null : normalizeText(city);

  PriceGrade gradeOf(PriceObservation o) {
    if (!o.isFresh(now, maxAge)) return PriceGrade.stale;
    if (o.price.wholePacks == null) return PriceGrade.reported;
    if (o.isReliableSource && cityKey != null) return PriceGrade.confirmed;
    return PriceGrade.reported;
  }

  LineCost costLine(CartItem item) {
    LineCost none(NoPriceReason reason) =>
        LineCost(item: item, grade: PriceGrade.none, reason: reason);

    if (products != null &&
        !(products[item.productId]?.accepts(item.quantity) ?? false)) {
      return none(NoPriceReason.invalidProduct);
    }

    final forProduct = observations
        .where((o) => o.productId == item.productId)
        .toList();
    if (forProduct.isEmpty) return none(NoPriceReason.noObservation);

    final inCity = cityKey == null
        ? forProduct
        : forProduct.where((o) => normalizeText(o.city) == cityKey).toList();
    if (inCity.isEmpty) return none(NoPriceReason.otherCityOnly);

    final compatible = inCity
        .where((o) => o.price.packSize.dimension == item.quantity.dimension)
        .toList();
    if (compatible.isEmpty) return none(NoPriceReason.incompatibleUnit);

    // Best grade first; within a grade, the most recent observation.
    final graded = [for (final o in compatible) (o, gradeOf(o))];
    graded.sort((a, b) {
      final byGrade = a.$2.index.compareTo(b.$2.index);
      if (byGrade != 0) return byGrade;
      return b.$1.observedAt.compareTo(a.$1.observedAt);
    });
    final best = graded.first;

    return LineCost(
      item: item,
      grade: best.$2,
      cost: best.$1.price.costFor(item.quantity),
      observation: best.$1,
    );
  }

  final lines = [for (final i in items) costLine(i)];

  var confirmed = Money.zero;
  var estimate = Money.zero;
  for (final l in lines) {
    final c = l.cost;
    if (c == null) continue;
    estimate = estimate + c;
    if (l.grade == PriceGrade.confirmed) confirmed = confirmed + c;
  }

  final BudgetStatus status;
  if (lines.isEmpty) {
    status = BudgetStatus.pending;
  } else if (confirmed > budget) {
    status = BudgetStatus.overBudget;
  } else if (lines.every((l) => l.grade == PriceGrade.confirmed)) {
    status = BudgetStatus.withinBudget;
  } else {
    status = BudgetStatus.pending;
  }

  return BudgetSummary(
    budget: budget,
    status: status,
    lines: lines,
    confirmedTotal: confirmed,
    estimateTotal: estimate,
    maxAge: maxAge,
  );
}
