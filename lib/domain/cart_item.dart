import 'units.dart';

enum ItemPriority {
  essential('Essential'),
  flexible('Flexible'),
  optional('Optional');

  const ItemPriority(this.label);
  final String label;
}

enum ItemSource { manual, ai, recipe, scan, essentialsCheck, groceryPlan }

class CartItem {
  const CartItem({
    required this.productId,
    required this.quantity,
    this.rangeLow,
    this.rangeHigh,
    this.priority = ItemPriority.flexible,
    this.source = ItemSource.manual,
    this.quantityEdited = false,
    this.revision,
    this.planningId,
    this.notes = '',
    this.categoryId,
    this.displayUnit,
    this.priceQuoteKey,
  });

  final String productId;

  /// Unique edit token; legacy items are assigned one when next edited.
  final String? revision;

  /// Stable while this entry belongs to the cart, including quantity edits.
  final String? planningId;
  final Quantity quantity;
  final String notes;
  final String? categoryId;
  final Unit? displayUnit;
  final String? priceQuoteKey;
  String get quantityLabel => quantity.format(unit: displayUnit);

  /// Suggested range, if a starting estimate exists. Null means "unknown".
  final Quantity? rangeLow;
  final Quantity? rangeHigh;

  final ItemPriority priority;
  final ItemSource source;

  /// True once the user changed the quantity themselves.
  /// Recalculation must never overwrite an edited quantity.
  final bool quantityEdited;

  CartItem copyWith({
    Quantity? quantity,
    Quantity? rangeLow,
    Quantity? rangeHigh,
    ItemPriority? priority,
    bool? quantityEdited,
    String? revision,
    String? planningId,
    String? notes,
    String? categoryId,
    Unit? displayUnit,
    String? priceQuoteKey,
    bool clearPriceChoice = false,
    bool clearEstimate = false,
  }) => CartItem(
    productId: productId,
    revision: revision ?? this.revision,
    planningId: planningId ?? this.planningId,
    quantity: quantity ?? this.quantity,
    rangeLow: clearEstimate ? null : rangeLow ?? this.rangeLow,
    rangeHigh: clearEstimate ? null : rangeHigh ?? this.rangeHigh,
    priority: priority ?? this.priority,
    source: source,
    quantityEdited: quantityEdited ?? this.quantityEdited,
    notes: notes ?? this.notes,
    categoryId: categoryId ?? this.categoryId,
    displayUnit: displayUnit ?? this.displayUnit,
    priceQuoteKey: clearPriceChoice
        ? null
        : priceQuoteKey ?? this.priceQuoteKey,
  );
}
