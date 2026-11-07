import 'units.dart';

enum StockLevel {
  have('Have'),
  low('Low'),
  out('Out');

  const StockLevel(this.label);
  final String label;
}

enum PantrySource { manual, shoppingTrip }

/// Why a pantry entry can or cannot reduce a suggested quantity.
enum PantryUse { usable, outOfStock, lowStock, amountUnknown, stale, expired }

/// A confirmation older than this is not relied on. A tunable assumption.
const kPantryConfirmationMaxAge = Duration(days: 14);

class PantryItem {
  const PantryItem({
    required this.productId,
    required this.level,
    required this.confirmedAt,
    required this.source,
    this.quantity,
    this.bestBefore,
  });

  final String productId;
  final StockLevel level;

  /// Null means "amount not recorded". Never treated as zero.
  final Quantity? quantity;

  /// When the person last confirmed this entry.
  final DateTime confirmedAt;
  final PantrySource source;

  /// A date the person typed in. Never guessed, never inferred.
  final DateTime? bestBefore;

  bool isFresh(DateTime now) =>
      now.difference(confirmedAt) <= kPantryConfirmationMaxAge;

  /// Expired only after the best-before date has fully passed.
  bool isExpired(DateTime now) {
    final b = bestBefore;
    if (b == null) return false;
    return DateTime(now.year, now.month, now.day).isAfter(b);
  }

  PantryUse use(DateTime now) {
    if (level == StockLevel.out) return PantryUse.outOfStock;
    if (level == StockLevel.low) return PantryUse.lowStock;
    if (isExpired(now)) return PantryUse.expired;
    if (!isFresh(now)) return PantryUse.stale;
    if (quantity == null) return PantryUse.amountUnknown;
    return PantryUse.usable;
  }

  bool isUsable(DateTime now) => use(now) == PantryUse.usable;

  PantryItem copyWith({DateTime? confirmedAt}) => PantryItem(
    productId: productId,
    level: level,
    quantity: quantity,
    confirmedAt: confirmedAt ?? this.confirmedAt,
    source: source,
    bestBefore: bestBefore,
  );
}

/// What a suggested range becomes after subtracting confirmed stock.
class PantryAdjustment {
  const PantryAdjustment({
    required this.stock,
    required this.netLow,
    required this.netHigh,
  });

  final Quantity stock;
  final Quantity netLow;
  final Quantity netHigh;

  /// Stock covers even the high end of the estimate.
  bool get coversEstimate => netHigh.amount == 0;

  /// Stock covers the low end, but maybe not the high end.
  bool get coversLowEnd => netLow.amount == 0;
}

/// Pure. Returns null unless the stock is usable and in the same kind of
/// unit as the estimate. Nothing is ever subtracted from unknown stock.
PantryAdjustment? pantryAdjustment({
  required Quantity rangeLow,
  required Quantity rangeHigh,
  required PantryItem? pantry,
  required DateTime now,
}) {
  if (pantry == null || !pantry.isUsable(now)) return null;
  final stock = pantry.quantity!;
  if (stock.dimension != rangeLow.dimension) return null;
  return PantryAdjustment(
    stock: stock,
    netLow: rangeLow.minusFloorZero(stock),
    netHigh: rangeHigh.minusFloorZero(stock),
  );
}
