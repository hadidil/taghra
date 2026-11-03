import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/persistence.dart';
import '../../data/starter_quantities.dart';
import '../../domain/cart_item.dart';
import '../../domain/product.dart';
import '../../domain/units.dart';

/// Step size for the + / - buttons. Finer below 1 kg / 1 L.
Quantity quantityStep(Quantity current) {
  switch (current.dimension) {
    case Dimension.mass:
    case Dimension.volume:
      return Quantity.base(current.amount < 1000 ? 50 : 100, current.dimension);
    default:
      return Quantity.base(1, current.dimension);
  }
}

class Cart extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() => loadCart(ref.read(localStoreProvider));

  void _set(List<CartItem> next) {
    state = next;
    saveCart(ref.read(localStoreProvider), next);
  }

  /// Adds products that are not in the cart yet. Existing items,
  /// including edited quantities, are never touched. Returns how many
  /// were added.
  int addProducts(
    Iterable<Product> products, {
    ItemSource source = ItemSource.manual,
  }) {
    final existing = state.map((i) => i.productId).toSet();
    final added = <CartItem>[];
    for (final p in products) {
      if (existing.contains(p.id)) continue;
      final starter = kPlaceholderStarterQuantities[p.id];
      added.add(
        CartItem(
          productId: p.id,
          quantity: starter?.low ?? Quantity.of(1, Unit.each),
          rangeLow: starter?.low,
          rangeHigh: starter?.high,
          source: source,
        ),
      );
    }
    if (added.isNotEmpty) _set([...state, ...added]);
    return added.length;
  }

  void increase(String productId) => _update(productId, (i) {
    final step = quantityStep(i.quantity);
    return i.copyWith(quantity: i.quantity + step, quantityEdited: true);
  });

  /// Never goes to zero. Removing an item is a separate, explicit action.
  void decrease(String productId) => _update(productId, (i) {
    final step = quantityStep(i.quantity);
    if (i.quantity.amount - step.amount <= 0) return i;
    return i.copyWith(
      quantity: i.quantity.minusFloorZero(step),
      quantityEdited: true,
    );
  });

  void setPriority(String productId, ItemPriority priority) =>
      _update(productId, (i) => i.copyWith(priority: priority));

  ({CartItem item, int index})? remove(String productId) {
    final index = state.indexWhere((i) => i.productId == productId);
    if (index < 0) return null;
    final item = state[index];
    _set([...state]..removeAt(index));
    return (item: item, index: index);
  }

  void restore(CartItem item, int index) {
    if (state.any((i) => i.productId == item.productId)) return;
    final at = index > state.length ? state.length : index;
    _set([...state]..insert(at, item));
  }

  void _update(String productId, CartItem Function(CartItem) change) {
    _set([for (final i in state) i.productId == productId ? change(i) : i]);
  }
}

final cartProvider = NotifierProvider<Cart, List<CartItem>>(Cart.new);
