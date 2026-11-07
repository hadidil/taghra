import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/shopping_persistence.dart';
import '../../domain/shopping.dart';
import '../budget/budget_providers.dart';
import '../cart/cart_provider.dart';
import '../pantry/pantry_providers.dart';

String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

class PurchaseHistory extends Notifier<List<Purchase>> {
  @override
  List<Purchase> build() => loadPurchases(ref.read(localStoreProvider));

  void add(Purchase purchase) {
    final next = [...state, purchase];
    state = next;
    savePurchases(ref.read(localStoreProvider), next);
  }
}

final purchaseHistoryProvider =
    NotifierProvider<PurchaseHistory, List<Purchase>>(PurchaseHistory.new);

class ActiveTrip extends Notifier<ShoppingTrip?> {
  @override
  ShoppingTrip? build() => loadActiveTrip(ref.read(localStoreProvider));

  void _set(ShoppingTrip? next) {
    state = next;
    saveActiveTrip(ref.read(localStoreProvider), next);
  }

  /// Does nothing if a trip is already active or the cart is empty.
  void start() {
    if (state != null) return;
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;
    _set(
      ShoppingTrip.fromCart(
        cart,
        id: _newId(),
        now: DateTime.now(),
        budget: ref.read(budgetAmountProvider),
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

  /// Saves the confirmed purchase, then clears the trip. The record is
  /// saved first so nothing is lost if the app stops in between.
  /// Returns null (and changes nothing) if nothing is ticked.
  ///
  /// [addToPantry] is only true when the person chose it. Substituted
  /// items are never added, because the real product is unknown.
  Purchase? finish({
    required bool removeBoughtFromCart,
    bool addToPantry = false,
  }) {
    final trip = state;
    if (trip == null || trip.checkedCount == 0) return null;

    final purchase = buildPurchase(
      trip,
      id: _newId(),
      completedAt: DateTime.now(),
    );
    ref.read(purchaseHistoryProvider.notifier).add(purchase);

    if (removeBoughtFromCart) {
      final cart = ref.read(cartProvider.notifier);
      for (final l in trip.lines) {
        if (l.isFullyBought) cart.remove(l.productId);
      }
    }

    if (addToPantry) {
      ref.read(pantryProvider.notifier).recordPurchases([
        for (final l in trip.lines)
          if (l.checked && l.substituteName == null) (l.productId, l.bought),
      ], now: DateTime.now());
    }

    _set(null);
    return purchase;
  }
}

final activeTripProvider = NotifierProvider<ActiveTrip, ShoppingTrip?>(
  ActiveTrip.new,
);
