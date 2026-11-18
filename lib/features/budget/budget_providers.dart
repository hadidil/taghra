import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../data/product_catalog.dart';
import '../../domain/budget.dart';
import '../../domain/budget_proposal.dart';
import '../../domain/price_observation.dart';
import '../cart/cart_provider.dart';
import '../profile/profile_providers.dart';
import '../shop/product_preferences.dart';

export '../profile/profile_providers.dart' show priceCityProvider, PriceCity;

final budgetAmountProvider = Provider<Money>(
  (ref) => ref.watch(profileProvider).budget,
);

class PriceObservations extends Notifier<List<PriceObservation>> {
  @override
  List<PriceObservation> build() =>
      loadPriceObservations(ref.read(localStoreProvider));

  Future<bool> add(
    PriceObservation observation, {
    bool useCityForBudget = false,
  }) {
    final product = ref
        .read(productCatalogProvider)
        .byId(observation.productId);
    if (!observation.hasValidMetadata ||
        !observation.fitsProduct(product) ||
        observation.price.wholePacks == null ||
        observation.observedAt.isAfter(ref.read(planningClockProvider)())) {
      throw const FormatException(
        'Review the price, date, city and unit for this exact product.',
      );
    }
    if (state.any(
      (quote) =>
          quote.key == observation.key ||
          quote.evidenceKey == observation.evidenceKey,
    )) {
      throw const FormatException('This price observation is already saved.');
    }
    final next = [...state, observation];
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    final store = ref.read(localStoreProvider);
    return coordinator.save(() async {
      if (useCityForBudget) {
        await store.writeBatch({
          kPricesKey: encodePriceObservations(next),
          kCityKey: observation.city.trim(),
        });
        ref.invalidate(priceCityProvider);
      } else {
        await savePriceObservations(store, next);
      }
      state = next;
    }, exclusive: true);
  }
}

final priceObservationsProvider =
    NotifierProvider<PriceObservations, List<PriceObservation>>(
      PriceObservations.new,
    );

final budgetInputsProvider = Provider<BudgetInputs>((ref) {
  return BudgetInputs(
    items: ref.watch(cartProvider),
    observations: ref.watch(priceObservationsProvider),
    profile: ref.watch(profileProvider),
    city: ref.watch(priceCityProvider),
    products: {
      for (final product in ref.watch(productCatalogProvider).products)
        product.id: product,
    },
    preferences: ref.watch(productPreferencesProvider),
  );
});

final budgetSummaryProvider = Provider<BudgetSummary>((ref) {
  ref.watch(planningTimeProvider);
  return ref
      .watch(budgetInputsProvider)
      .calculate(ref.watch(planningClockProvider)());
});

final budgetProposalsProvider = Provider<List<BudgetProposal>>((ref) {
  ref.watch(planningTimeProvider);
  return ref
      .watch(budgetInputsProvider)
      .proposals(ref.watch(planningClockProvider)());
});

final approveWholePackProvider = Provider<Future<bool> Function(LineCost)>((
  ref,
) {
  return (preview) {
    final budget = ref
        .read(budgetInputsProvider)
        .calculate(ref.read(planningClockProvider)());
    final current = budget.lineFor(preview.item.productId);
    if (current == null ||
        !current.needsPackReview ||
        !identical(current.item, preview.item) ||
        current.observation?.key != preview.observation?.key ||
        current.selected?.purchasable != preview.selected?.purchasable) {
      throw const FormatException(
        'The cart or quote changed. Review the whole-pack amount again.',
      );
    }
    return ref
        .read(cartProvider.notifier)
        .approvePurchaseQuantity(current.item, current.selected!.purchasable);
  };
});

final approveBudgetProposalProvider =
    Provider<Future<bool> Function(BudgetProposal)>((ref) {
      return (reviewed) {
        if (reviewed.kind == BudgetProposalKind.keep) return Future.value(true);
        final inputs = ref.read(budgetInputsProvider);
        final current = inputs
            .proposals(ref.read(planningClockProvider)())
            .where(reviewed.sameReview)
            .firstOrNull;
        if (current == null) {
          throw const FormatException(
            'The cart, budget or price evidence changed. Open a new review.',
          );
        }
        if (current.kind == BudgetProposalKind.raiseLimit) {
          return ref
              .read(profileProvider.notifier)
              .saveWithCity(
                inputs.profile.withBudget(
                  inputs.profile.budgetMode,
                  current.after.budget,
                ),
                inputs.city ?? '',
              );
        }
        return ref
            .read(cartProvider.notifier)
            .approveBudgetChange(
              current.beforeLine!.item,
              current.afterLine!.item,
            );
      };
    });
