import 'units.dart';

enum ItemPriority {
  essential('Essential'),
  flexible('Flexible'),
  optional('Optional');

  const ItemPriority(this.label);
  final String label;
}

enum ItemSource { manual, ai, recipe, scan, essentialsCheck }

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
  });

  final String productId;

  /// Unique edit token; legacy items are assigned one when next edited.
  final String? revision;
  final Quantity quantity;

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
  }) => CartItem(
    productId: productId,
    revision: revision ?? this.revision,
    quantity: quantity ?? this.quantity,
    rangeLow: rangeLow ?? this.rangeLow,
    rangeHigh: rangeHigh ?? this.rangeHigh,
    priority: priority ?? this.priority,
    source: source,
    quantityEdited: quantityEdited ?? this.quantityEdited,
  );
}
