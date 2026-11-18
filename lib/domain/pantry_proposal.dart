import 'cart_item.dart';
import 'pantry.dart';
import 'units.dart';

class PantryPlan {
  const PantryPlan(this.use, {this.adjustment, this.target});

  final PantryUse use;
  final PantryAdjustment? adjustment;

  /// A zero target is an explicit removal option. Null means no change offered.
  final Quantity? target;
}

PantryPlan planWithPantry({
  required CartItem item,
  required PantryItem? stock,
  required DateTime now,
}) {
  final use = matchingPantryUse(
    productId: item.productId,
    dimension: item.quantity.dimension,
    pantry: stock,
    now: now,
  );
  final low = item.rangeLow;
  final high = item.rangeHigh;
  if (use != PantryUse.usable ||
      low == null ||
      high == null ||
      low.dimension != item.quantity.dimension) {
    return PantryPlan(use);
  }
  final adjustment = pantryAdjustment(
    rangeLow: low,
    rangeHigh: high,
    pantry: stock,
    now: now,
  );
  if (adjustment == null) return PantryPlan(use);
  if (item.quantityEdited) return PantryPlan(use, adjustment: adjustment);

  final preferred =
      item.priority == ItemPriority.essential || adjustment.coversLowEnd
      ? adjustment.netHigh
      : adjustment.netLow;
  // Also cap the deduction against the current shopping quantity. The fresh
  // reference range may differ from the quantity the shopper has kept.
  final currentNet = item.quantity.minusFloorZero(adjustment.stock);
  final reduced =
      item.priority == ItemPriority.essential ||
          adjustment.coversLowEnd ||
          preferred.amount < currentNet.amount
      ? preferred
      : currentNet;
  return PantryPlan(
    use,
    adjustment: adjustment,
    target: adjustment.coversEstimate
        ? adjustment.netHigh
        : reduced.amount > 0 &&
              reduced.amount >= adjustment.netLow.amount &&
              reduced.amount < item.quantity.amount
        ? reduced
        : null,
  );
}
