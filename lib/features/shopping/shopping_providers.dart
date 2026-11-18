import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../data/save_coordinator.dart';
import '../../data/purchase_completion.dart';
import '../../data/shopping_persistence.dart';
import '../../domain/shopping.dart';
import '../../domain/pantry.dart';
import '../budget/budget_providers.dart';
import '../cart/cart_provider.dart';
import '../pantry/pantry_providers.dart';

String _newId() => newLocalId();

class PurchaseHistory extends Notifier<List<Purchase>> {
  @override
  List<Purchase> build() => loadPurchases(ref.read(localStoreProvider));

  void add(Purchase purchase) {
    ref.read(saveCoordinatorProvider).checkEditable();
    final next = [...state, purchase];
    state = next;
    final store = ref.read(localStoreProvider);
    ref.read(saveCoordinatorProvider).save(() => savePurchases(store, next));
  }
}

final purchaseHistoryProvider =
    NotifierProvider<PurchaseHistory, List<Purchase>>(PurchaseHistory.new);

class ActiveTrip extends Notifier<ShoppingTrip?> {
  @override
  ShoppingTrip? build() => loadActiveTrip(ref.read(localStoreProvider));

  void _set(ShoppingTrip? next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    ref.read(saveCoordinatorProvider).save(() => saveActiveTrip(store, next));
  }

  /// Does nothing if a trip is already active or the cart is empty.
  void start() {
    if (state != null) return;
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    final catalog = ref.read(productCatalogProvider);
    if (cart.any(
      (item) => !catalog.byId(item.productId).accepts(item.quantity),
    )) {
      throw const FormatException(
        'Review legacy units in your cart before starting a new trip.',
      );
    }
    final now = ref.read(planningClockProvider)();
    final budget = ref.read(budgetInputsProvider).calculate(now);
    if (budget.lines.any((line) => line.needsPackReview)) {
      throw const FormatException(
        'Review whole-pack quantities in the cart before starting a new trip.',
      );
    }
    _set(
      ShoppingTrip.fromCart(
        cart,
        id: _newId(),
        now: now,
        budget: budget.budget,
        budgetMode: budget.mode,
        plannedCost: budget.plannedTotal,
      ),
    );
  }

  void toggle(String productId) =>
      updateLine(productId, (l) => l.copyWith(checked: !l.checked));

  void updateLine(String productId, TripLine Function(TripLine) change) {
    final trip = state;
    if (trip == null) return;
    _set(
      trip.withLines([
        for (final l in trip.lines) l.productId == productId ? change(l) : l,
      ]),
    );
  }

  /// Discards the trip. The cart and saved history are untouched.
  void cancel() => _set(null);

  Future<Purchase?>? _finishing;

  /// Confirmation becomes visible only after the complete transaction is saved.
  /// On failure the exclusive queue retains the exact approved operation for Retry.
  Future<Purchase?> finish({
    required bool removeBoughtFromCart,
    bool addToPantry = false,
    List<PantryTransfer>? approvedTransfers,
  }) {
    if (_finishing != null) return _finishing!;
    final trip = state;
    final coordinator = ref.read(saveCoordinatorProvider);
    if (trip == null || trip.checkedCount == 0 || coordinator.locked) {
      return Future.value(null);
    }
    final store = ref.read(localStoreProvider);
    final completedAt = ref.read(planningClockProvider)();
    final selectedIds = approvedTransfers
        ?.map((entry) => entry.productId)
        .toSet();
    if (addToPantry && approvedTransfers != null) {
      final current = previewTripPantry(
        trip,
        ref.read(pantryProvider),
        completedAt,
      );
      if (approvedTransfers.any((entry) => !current.any(entry.samePreview))) {
        throw const FormatException(
          'Pantry stock changed. Review the updated quantities.',
        );
      }
    }
    Purchase? result;
    final attempt = coordinator.save(() async {
      result = await completePurchase(
        store,
        trip,
        removeBoughtFromCart: removeBoughtFromCart,
        addToPantry: addToPantry,
        completedAt: completedAt,
        pantryProductIds: selectedIds,
      );
      ref.invalidate(cartProvider);
      ref.invalidate(pantryProvider);
      ref.invalidate(purchaseHistoryProvider);
      state = loadActiveTrip(store);
    }, exclusive: true);
    _finishing = attempt.then((saved) => saved ? result : null).whenComplete(
      () {
        _finishing = null;
      },
    );
    return _finishing!;
  }
}

final activeTripProvider = NotifierProvider<ActiveTrip, ShoppingTrip?>(
  ActiveTrip.new,
);
