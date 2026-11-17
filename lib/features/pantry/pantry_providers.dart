import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/pantry_persistence.dart';
import '../../domain/pantry.dart';
import '../../domain/units.dart';

/// Only products the person has recorded appear here. A missing product
/// means unknown stock, never zero.
class Pantry extends Notifier<Map<String, PantryItem>> {
  @override
  Map<String, PantryItem> build() => loadPantry(ref.read(localStoreProvider));

  Future<bool> _set(Map<String, PantryItem> next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    return ref
        .read(saveCoordinatorProvider)
        .save(() => savePantry(store, next));
  }

  Future<bool> set(PantryItem item) => _set({...state, item.productId: item});

  /// Back to unknown.
  void remove(String productId) => _set({...state}..remove(productId));

  /// "Still have it": refreshes the confirmation date only.
  void reconfirm(String productId, DateTime now) {
    final item = state[productId];
    if (item == null || item.level == StockLevel.out) return;
    _set({...state, productId: item.copyWith(confirmedAt: now)});
  }

  /// Called only when the person chose to add a finished trip to the
  /// pantry. Adds to existing stock only if it is still usable and in the
  /// same kind of unit. Otherwise the new amount replaces it, and the old
  /// best-before date is dropped because the new batch's date is unknown.
  void recordPurchases(
    Iterable<(String, Quantity)> lines, {
    required DateTime now,
  }) {
    final next = {...state};
    for (final (id, bought) in lines) {
      final existing = next[id];
      var amount = bought;
      if (existing != null &&
          existing.isUsable(now) &&
          existing.quantity!.dimension == bought.dimension) {
        amount = existing.quantity! + bought;
      }
      next[id] = PantryItem(
        productId: id,
        level: StockLevel.have,
        quantity: amount,
        confirmedAt: now,
        source: PantrySource.shoppingTrip,
      );
    }
    _set(next);
  }
}

final pantryProvider = NotifierProvider<Pantry, Map<String, PantryItem>>(
  Pantry.new,
);
