import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../data/persistence.dart';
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

  void set(String city) {
    final trimmed = city.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    state = next;
    savePriceCity(ref.read(localStoreProvider), next);
  }
}

final priceCityProvider = NotifierProvider<PriceCity, String?>(PriceCity.new);

class PriceObservations extends Notifier<List<PriceObservation>> {
  @override
  List<PriceObservation> build() =>
      loadPriceObservations(ref.read(localStoreProvider));

  void add(PriceObservation observation) {
    final next = [...state, observation];
    state = next;
    savePriceObservations(ref.read(localStoreProvider), next);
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
  );
});
