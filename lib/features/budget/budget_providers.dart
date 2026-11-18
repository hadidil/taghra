import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../data/product_catalog.dart';
import '../../domain/budget.dart';
import '../../domain/price_observation.dart';
import '../cart/cart_provider.dart';
import '../profile/profile_providers.dart';

/// The planning limit from the household profile (default 350 MAD).
final budgetAmountProvider = Provider<Money>(
  (ref) => ref.watch(profileProvider).budget,
);

/// Null until the user enters a city.
class PriceCity extends Notifier<String?> {
  @override
  String? build() => loadPriceCity(ref.read(localStoreProvider));

  Future<bool> set(String city) {
    final trimmed = city.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    return ref
        .read(saveCoordinatorProvider)
        .save(() => savePriceCity(store, next));
  }
}

final priceCityProvider = NotifierProvider<PriceCity, String?>(PriceCity.new);

class PriceObservations extends Notifier<List<PriceObservation>> {
  @override
  List<PriceObservation> build() =>
      loadPriceObservations(ref.read(localStoreProvider));

  Future<bool> add(PriceObservation observation) {
    final next = [...state, observation];
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    return ref
        .read(saveCoordinatorProvider)
        .save(() => savePriceObservations(store, next));
  }
}

final priceObservationsProvider =
    NotifierProvider<PriceObservations, List<PriceObservation>>(
      PriceObservations.new,
    );

final budgetSummaryProvider = Provider<BudgetSummary>((ref) {
  return calculateBudget(
    items: ref.watch(cartProvider),
    observations: ref.watch(priceObservationsProvider),
    budget: ref.watch(budgetAmountProvider),
    now: DateTime.now(),
    city: ref.watch(priceCityProvider),
    products: {
      for (final product in ref.watch(productCatalogProvider).products)
        product.id: product,
    },
  );
});
