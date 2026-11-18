import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../data/product_catalog.dart';
import '../../domain/category.dart';
import '../../data/quantity_rules.dart';
import '../../domain/cart_item.dart';
import '../../domain/pantry.dart';
import '../../domain/pantry_proposal.dart';
import '../../domain/product.dart';
import '../../domain/quantity_engine.dart';
import '../../domain/units.dart';
import '../profile/profile_providers.dart';
import '../pantry/pantry_providers.dart';
import '../shop/current_selection.dart';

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
        final e = estimateFor(item.productId, inputs);
        if (e == null || e.low.dimension != item.quantity.dimension) {
          return item.rangeLow == null && item.rangeHigh == null
              ? item
              : item.copyWith(clearEstimate: true);
        }
        if (item.rangeLow == e.low && item.rangeHigh == e.high) return item;
        return item.copyWith(rangeLow: e.low, rangeHigh: e.high);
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
      state = applyEstimates(state, inputs);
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
    final added = _newItems(products, source);
    if (added.isNotEmpty) _set([...state, ...added]);
    return added.length;
  }

  List<CartItem> _newItems(Iterable<Product> products, ItemSource source) {
    final inputs = EstimateInputs.fromProfile(ref.read(profileProvider));
    final existing = state.map((i) => i.productId).toSet();
    final added = <CartItem>[];
    for (final p in products) {
      if (!existing.add(p.id)) continue;
      final estimate = estimateFor(p.id, inputs);
      added.add(
        CartItem(
          productId: p.id,
          revision: newLocalId(),
          planningId: newLocalId(),
          quantity: estimate?.low ?? Quantity.of(1, p.defaultUnit),
          rangeLow: estimate?.low,
          rangeHigh: estimate?.high,
          source: source,
        ),
      );
    }
    return added;
  }

  Future<bool> addEssential(Product product) {
    final added = _newItems([product], ItemSource.essentialsCheck);
    if (added.isEmpty) {
      throw const FormatException('This item is already in your cart.');
    }
    return _saveApproved([...state, ...added]);
  }

  Future<bool> addSelectedProducts(List<Product> products) {
    final added = _newItems(products, ItemSource.manual);
    if (added.isEmpty) {
      throw const FormatException('These products are already in your cart.');
    }
    return _saveApproved(
      [...state, ...added],
      consumedSelection: {for (final item in added) item.productId},
    );
  }

  Future<bool> approveGroceryAdditions(
    List<CartItem> proposed,
    Set<String> selectedIds,
  ) {
    final catalog = ref.read(productCatalogProvider);
    final existing = {for (final item in state) item.productId};
    if (proposed.isEmpty ||
        proposed.any(
          (item) =>
              !existing.add(item.productId) ||
              !catalog.byId(item.productId).accepts(item.quantity) ||
              (item.displayUnit != null &&
                  item.displayUnit!.dimension != item.quantity.dimension),
        )) {
      throw const FormatException(
        'The cart changed. Review your grocery plan again.',
      );
    }
    return _saveApproved([
      ...state,
      for (final item in proposed)
        item.copyWith(revision: newLocalId(), planningId: newLocalId()),
    ], consumedSelection: selectedIds);
  }

  Future<bool> approveQuickQuantity(
    CartItem before,
    Quantity quantity,
    Unit unit,
  ) {
    if (!state.contains(before) ||
        !ref
            .read(productCatalogProvider)
            .byId(before.productId)
            .accepts(quantity) ||
        unit.dimension != quantity.dimension) {
      throw const FormatException(
        'The cart changed. Review the quantity again.',
      );
    }
    return _saveApproved([
      for (final item in state)
        if (identical(item, before))
          item.copyWith(
            quantity: quantity,
            displayUnit: unit,
            quantityEdited: true,
            revision: newLocalId(),
          )
        else
          item,
    ]);
  }

  Future<bool> _saveApproved(
    List<CartItem> next, {
    Set<String> consumedSelection = const {},
  }) {
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    final store = ref.read(localStoreProvider);
    final selection = consumedSelection.isEmpty
        ? null
        : ({...ref.read(currentSelectionProvider)}
            ..removeAll(consumedSelection));
    final keys = [kCartKey, if (selection != null) currentSelectionKey];
    store.ensureWritable(keys);
    return coordinator.save(() async {
      if (selection == null) {
        await saveCart(store, next);
      } else {
        await store.writeBatch({
          kCartKey: encodeCart(next),
          currentSelectionKey: encodeCurrentSelection(selection),
        });
        ref.read(currentSelectionProvider.notifier).publish(selection);
      }
      state = applyEstimates(
        next,
        EstimateInputs.fromProfile(ref.read(profileProvider)),
      );
    }, exclusive: true);
  }

  Future<bool> approveBudgetChange(CartItem before, CartItem after) {
    final catalog = ref.read(productCatalogProvider);
    final changesAmount =
        before.quantity != after.quantity ||
        before.productId != after.productId;
    if (!state.contains(before) ||
        before.priority == ItemPriority.essential ||
        (before.quantityEdited && changesAmount) ||
        !catalog.byId(after.productId).accepts(after.quantity) ||
        state.any(
          (item) =>
              !identical(item, before) && item.productId == after.productId,
        )) {
      throw const FormatException(
        'The cart changed. Review the proposal again.',
      );
    }
    return _saveApproved([
      for (final item in state)
        if (identical(item, before))
          after.copyWith(revision: newLocalId())
        else
          item,
    ]);
  }

  Future<bool> approvePurchaseQuantity(CartItem before, Quantity quantity) {
    if (!state.contains(before) ||
        quantity.amount <= before.quantity.amount ||
        quantity.dimension != before.quantity.dimension) {
      throw const FormatException(
        'The cart or quote changed. Review the whole-pack amount again.',
      );
    }
    return _approveQuantity(before, quantity);
  }

  Future<bool> clearBudgetPriceChoice(CartItem before) {
    if (!state.contains(before) || before.priceQuoteKey == null) {
      throw const FormatException('The cart changed. Review the item again.');
    }
    return _saveApproved([
      for (final item in state)
        if (identical(item, before))
          item.copyWith(clearPriceChoice: true, revision: newLocalId())
        else
          item,
    ]);
  }

  Future<bool> approveEstimate(CartItem preview, Quantity target) {
    final estimate = estimateFor(
      preview.productId,
      EstimateInputs.fromProfile(ref.read(profileProvider)),
    );
    if (!state.contains(preview) ||
        preview.quantityEdited ||
        estimate?.preferredQuantity(preview.priority) != target ||
        preview.quantity.dimension != target.dimension ||
        preview.quantity == target) {
      throw const FormatException('The estimate changed. Review it again.');
    }
    return _approveQuantity(preview, target);
  }

  Future<bool> approvePantry(
    CartItem preview,
    PantryItem stock,
    Quantity target,
  ) {
    final currentStock = ref.read(pantryProvider)[preview.productId];
    final plan = planWithPantry(
      item: preview,
      stock: currentStock,
      now: ref.read(planningClockProvider)(),
    );
    if (!state.contains(preview) ||
        !identical(currentStock, stock) ||
        plan.target != target) {
      throw const FormatException(
        'The cart or pantry changed. Review the current proposal.',
      );
    }
    return _approveQuantity(preview, target);
  }

  Future<bool> _approveQuantity(CartItem preview, Quantity target) =>
      _saveApproved([
        for (final current in state)
          if (!identical(current, preview))
            current
          else if (target.amount > 0)
            current.copyWith(
              quantity: target,
              quantityEdited: true,
              revision: newLocalId(),
            ),
      ]);

  /// Explicit manual changes never update product preferences. New product
  /// identity and its cart reference are one acknowledged journal transaction.
  Future<bool> saveManual({
    required Product product,
    required Quantity quantity,
    required Unit displayUnit,
    required String categoryId,
    required ItemPriority priority,
    String notes = '',
    bool merge = false,
    bool editing = false,
  }) {
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    product.validate();
    if (!product.accepts(quantity) ||
        displayUnit.dimension != quantity.dimension ||
        !kCategories.any((c) => c.id == product.categoryId) ||
        !kCategories.any((c) => c.id == categoryId) ||
        notes.length > 500) {
      throw const FormatException('Review the quantity, unit and category');
    }
    final matches = state.where((i) => i.productId == product.id);
    final previous = matches.isEmpty ? null : matches.first;
    if (editing && previous == null) {
      throw const FormatException(
        'This item was removed. Add it again explicitly.',
      );
    }
    if (!editing && previous != null && !merge) {
      throw const FormatException(
        'This exact product is already in the cart. Choose Add to existing or Edit.',
      );
    }
    if (merge &&
        previous != null &&
        previous.quantity.dimension != quantity.dimension) {
      throw const FormatException(
        'These units cannot be merged. Review the existing item first.',
      );
    }
    final item = CartItem(
      productId: product.id,
      quantity: merge && previous != null
          ? previous.quantity + quantity
          : quantity,
      priority: merge && previous != null ? previous.priority : priority,
      notes: merge && previous != null ? previous.notes : notes,
      categoryId: merge && previous != null ? previous.categoryId : categoryId,
      displayUnit: merge && previous != null
          ? previous.displayUnit ?? displayUnit
          : displayUnit,
      source: previous?.source ?? ItemSource.manual,
      quantityEdited: true,
      revision: newLocalId(),
      planningId: previous == null ? newLocalId() : previous.planningId,
      priceQuoteKey: previous?.priceQuoteKey,
    );
    final planned = applyEstimates([
      item,
    ], EstimateInputs.fromProfile(ref.read(profileProvider))).single;
    final next = previous == null
        ? [...state, planned]
        : [
            for (final current in state)
              current.productId == product.id ? planned : current,
          ];
    final store = ref.read(localStoreProvider);
    final customs = loadCustomProducts(store);
    final keys = [kCartKey, if (product.isCustom) customProductsKey];
    store.ensureWritable(keys);
    final known = ref.read(productCatalogProvider).byId(product.id);
    if (!product.isCustom &&
        (known.isUnavailable ||
            known.dimension != product.dimension ||
            known.form != product.form)) {
      throw const FormatException(
        'Use a catalog product or create a custom item',
      );
    }
    if (product.isCustom) {
      if (!product.id.startsWith('custom:') || product.id.length <= 7) {
        throw const FormatException('Invalid product ID');
      }
      if (product.genericProductId != null &&
          ref
              .read(productCatalogProvider)
              .byId(product.genericProductId!)
              .isUnavailable) {
        throw const FormatException('The related product is unavailable');
      }
      final previousProduct = customs[product.id];
      if (previousProduct != null &&
          (previousProduct.dimension != product.dimension ||
              previousProduct.form != product.form ||
              previousProduct.packContents != product.packContents ||
              previousProduct.genericProductId != product.genericProductId)) {
        throw const FormatException(
          'Create a separate variant to change its units or pack size',
        );
      }
      customs[product.id] = product;
    }
    final changes = <String, String?>{
      kCartKey: encodeCart(next),
      if (product.isCustom) customProductsKey: encodeCustomProducts(customs),
    };
    return coordinator.save(() async {
      store.ensureWritable(keys);
      await store.writeBatch(changes);
      if (product.isCustom) {
        ref.read(customProductsProvider.notifier).publish(customs);
      }
      state = next;
    }, exclusive: true);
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
