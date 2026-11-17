import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../data/quantity_rules.dart';
import '../../domain/cart_item.dart';
import '../../domain/product.dart';
import '../../domain/quantity_engine.dart';
import '../../domain/units.dart';
import '../profile/profile_providers.dart';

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

/// Refreshes estimates for the given answers. A quantity the user edited
/// is never touched. Only its reference range is refreshed.
List<CartItem> applyEstimates(List<CartItem> items, EstimateInputs inputs) {
  return [
    for (final item in items)
      () {
        final rule = quantityRuleFor(item.productId);
        if (rule == null) return item;
        final e = estimateQuantity(rule, inputs);
        return item.copyWith(
          revision: (item.rangeLow != e.low || item.rangeHigh != e.high)
              ? newLocalId()
              : null,
          quantity: item.quantityEdited ? null : e.low,
          rangeLow: e.low,
          rangeHigh: e.high,
        );
      }(),
  ];
}

class Cart extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() {
    // When the household answers change, refresh the suggestions.
    ref.listen(profileProvider, (previous, next) {
      final inputs = EstimateInputs.fromProfile(next);
      if (previous != null && EstimateInputs.fromProfile(previous) == inputs) {
        return;
      }
      _set(applyEstimates(state, inputs));
    });

    final inputs = EstimateInputs.fromProfile(ref.read(profileProvider));
    return applyEstimates(loadCart(ref.read(localStoreProvider)), inputs);
  }

  void _set(List<CartItem> next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    ref.read(saveCoordinatorProvider).save(() => saveCart(store, next));
  }

  /// Adds products that are not in the cart yet. Existing items,
  /// including edited quantities, are never touched. Returns how many
  /// were added.
  int addProducts(
    Iterable<Product> products, {
    ItemSource source = ItemSource.manual,
  }) {
    final inputs = EstimateInputs.fromProfile(ref.read(profileProvider));
    final existing = state.map((i) => i.productId).toSet();
    final added = <CartItem>[];
    for (final p in products) {
      if (existing.contains(p.id)) continue;
      final rule = quantityRuleFor(p.id);
      if (rule == null) {
        added.add(
          CartItem(
            productId: p.id,
            revision: newLocalId(),
            quantity: Quantity.of(1, Unit.each),
            source: source,
          ),
        );
      } else {
        final e = estimateQuantity(rule, inputs);
        added.add(
          CartItem(
            productId: p.id,
            revision: newLocalId(),
            quantity: e.low,
            rangeLow: e.low,
            rangeHigh: e.high,
            source: source,
          ),
        );
      }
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

  /// Sets an exact quantity the person approved. It counts as their own
  /// edit, so later recalculations never overwrite it. Zero amounts and
  /// a different kind of unit are ignored.
  void setQuantity(String productId, Quantity quantity) => _update(productId, (
    i,
  ) {
    if (quantity.amount <= 0 || quantity.dimension != i.quantity.dimension) {
      return i;
    }
    return i.copyWith(quantity: quantity, quantityEdited: true);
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
    _set([...state]..insert(at, item.copyWith(revision: newLocalId())));
  }

  CartItem _revised(CartItem previous, CartItem next) =>
      identical(previous, next)
      ? previous
      : next.copyWith(revision: newLocalId());

  void _update(String productId, CartItem Function(CartItem) change) {
    _set([
      for (final i in state)
        i.productId == productId ? _revised(i, change(i)) : i,
    ]);
  }
}

final cartProvider = NotifierProvider<Cart, List<CartItem>>(Cart.new);
