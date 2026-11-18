import '../core/money.dart';
import 'budget_mode.dart';
import 'cart_item.dart';
import 'units.dart';

/// One planned item during a trip. [checked] only means "in my basket".
class TripLine {
  const TripLine({
    required this.productId,
    required this.planned,
    required this.bought,
    this.checked = false,
    this.paid,
    this.substituteName,
    this.cartRevision,
    this.notes = '',
    this.categoryId,
  });

  final String productId;

  /// Null on legacy trips: removal requires explicit review.
  final String? cartRevision;
  final String notes;
  final String? categoryId;

  /// Snapshot of the cart quantity when the trip started.
  final Quantity planned;

  /// What the person is actually taking. Starts equal to [planned].
  final Quantity bought;

  final bool checked;

  /// Total paid for [bought]. Null means "not entered", never zero.
  final Money? paid;

  /// Set when something else was bought instead of the planned product.
  final String? substituteName;

  /// Ticked, not substituted, and less than planned.
  bool get isPartial =>
      checked && substituteName == null && bought.compareTo(planned) < 0;

  /// Ticked, not substituted, and at least the planned quantity.
  bool get isFullyBought =>
      checked && substituteName == null && bought.compareTo(planned) >= 0;

  TripLine copyWith({
    Quantity? bought,
    bool? checked,
    Money? paid,
    bool clearPaid = false,
    String? substituteName,
    bool clearSubstitute = false,
  }) => TripLine(
    productId: productId,
    cartRevision: cartRevision,
    notes: notes,
    categoryId: categoryId,
    planned: planned,
    bought: bought ?? this.bought,
    checked: checked ?? this.checked,
    paid: clearPaid ? null : (paid ?? this.paid),
    substituteName: clearSubstitute
        ? null
        : (substituteName ?? this.substituteName),
  );
}

class ShoppingTrip {
  const ShoppingTrip({
    required this.id,
    required this.startedAt,
    required this.budget,
    required this.lines,
    this.budgetMode = BudgetMode.fixed,
    this.plannedCost,
  });

  factory ShoppingTrip.fromCart(
    List<CartItem> cart, {
    required String id,
    required DateTime now,
    required Money budget,
    BudgetMode budgetMode = BudgetMode.fixed,
    Money? plannedCost,
  }) => ShoppingTrip(
    id: id,
    startedAt: now,
    budget: budget,
    budgetMode: budgetMode,
    plannedCost: plannedCost,
    lines: [
      for (final i in cart)
        TripLine(
          productId: i.productId,
          planned: i.quantity,
          cartRevision: i.revision,
          notes: i.notes,
          categoryId: i.categoryId,
          bought: i.quantity,
        ),
    ],
  );

  final String id;
  final DateTime startedAt;

  /// The budget when the trip started.
  final Money budget;
  final BudgetMode budgetMode;
  final Money? plannedCost;
  final List<TripLine> lines;

  ShoppingTrip withLines(List<TripLine> next) => ShoppingTrip(
    id: id,
    startedAt: startedAt,
    budget: budget,
    lines: next,
    budgetMode: budgetMode,
    plannedCost: plannedCost,
  );

  int get checkedCount => lines.where((l) => l.checked).length;

  /// Sum of prices entered for ticked lines only.
  Money? get spent => Money.sumExact(
    lines.where((line) => line.checked).map((line) => line.paid).nonNulls,
  );

  int get checkedWithoutPrice =>
      lines.where((l) => l.checked && l.paid == null).length;

  bool get hasAnyPrice => lines.any((l) => l.checked && l.paid != null);
}

/// An item the person confirmed buying. Immutable once saved.
class PurchaseItem {
  const PurchaseItem({
    required this.productId,
    required this.planned,
    required this.bought,
    this.paid,
    this.substituteName,
    this.notes = '',
    this.categoryId,
  });

  final String productId;
  final String notes;
  final String? categoryId;
  final Quantity planned;
  final Quantity bought;
  final Money? paid;
  final String? substituteName;
}

/// A confirmed shopping trip. Never modified after it is saved.
class Purchase {
  const Purchase({
    required this.id,
    required this.startedAt,
    required this.completedAt,
    required this.budget,
    required this.items,
    required this.notBoughtProductIds,
    this.budgetMode = BudgetMode.fixed,
    this.plannedCost,
  });

  final String id;
  final DateTime startedAt;
  final DateTime completedAt;
  final Money budget;
  final BudgetMode budgetMode;
  final Money? plannedCost;
  final List<PurchaseItem> items;
  final List<String> notBoughtProductIds;

  /// Sum of the prices that were entered. Items without a price add nothing
  /// here, and are counted in [itemsWithoutPrice] instead.
  Money? get spent => Money.sumExact(items.map((item) => item.paid).nonNulls);

  int get itemsWithoutPrice => items.where((i) => i.paid == null).length;
}

/// Only ticked lines become purchase items. Unticked lines are recorded
/// as not bought.
Purchase buildPurchase(
  ShoppingTrip trip, {
  required String id,
  required DateTime completedAt,
}) => Purchase(
  id: id,
  startedAt: trip.startedAt,
  completedAt: completedAt,
  budget: trip.budget,
  budgetMode: trip.budgetMode,
  plannedCost: trip.plannedCost,
  items: [
    for (final l in trip.lines)
      if (l.checked)
        PurchaseItem(
          productId: l.productId,
          notes: l.notes,
          categoryId: l.categoryId,
          planned: l.planned,
          bought: l.bought,
          paid: l.paid,
          substituteName: l.substituteName,
        ),
  ],
  notBoughtProductIds: [
    for (final l in trip.lines)
      if (!l.checked) l.productId,
  ],
);
