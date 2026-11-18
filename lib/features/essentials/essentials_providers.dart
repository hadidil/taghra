import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/planning_clock.dart';
import '../../data/essential_review_persistence.dart';
import '../../data/essentials_catalog.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../data/quantity_rules.dart';
import '../../data/save_coordinator.dart';
import '../../data/shopping_persistence.dart';
import '../../domain/essential.dart';
import '../../domain/essential_review.dart';
import '../../domain/quantity_engine.dart';
import '../cart/cart_provider.dart';
import '../pantry/pantry_providers.dart';
import '../profile/profile_providers.dart';
import '../shop/product_preferences.dart';
import '../shopping/shopping_providers.dart';

class EssentialDecisions extends Notifier<Map<String, EssentialReview>> {
  @override
  Map<String, EssentialReview> build() =>
      loadEssentialReviews(ref.read(localStoreProvider));

  EssentialSuggestion _pending(String productId, DateTime now) {
    final pending = ref
        .read(_reviewContextProvider)(state, now)
        .where(
          (suggestion) =>
              suggestion.productId == productId && suggestion.pending,
        );
    if (pending.isEmpty) {
      throw const FormatException(
        'This suggestion changed. Review the current check.',
      );
    }
    return pending.first;
  }

  Future<bool> _set(Map<String, EssentialReview> next) {
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    final store = ref.read(localStoreProvider);
    store.ensureWritable([essentialReviewKey]);
    state = next;
    return coordinator.save(() => saveEssentialReviews(store, next));
  }

  Future<bool> set(String productId, EssentialDecision decision) {
    final now = ref.read(planningClockProvider)();
    final suggestion = _pending(productId, now);
    final profile = ref.read(profileProvider);
    return _set({
      ...state,
      productId: EssentialReview(
        decision: decision,
        answeredAt: now,
        expiresAt: now.add(reviewDuration(decision, profile)),
        contextKey: suggestion.contextKey,
      ),
    });
  }

  Future<bool> reset(String productId) => _set({...state}..remove(productId));

  Future<bool> add(String productId) {
    _pending(productId, ref.read(planningClockProvider)());
    final product = ref.read(productCatalogProvider).byId(productId);
    return ref.read(cartProvider.notifier).addEssential(product);
  }
}

final essentialDecisionsProvider =
    NotifierProvider<EssentialDecisions, Map<String, EssentialReview>>(
      EssentialDecisions.new,
    );

final _reviewContextProvider =
    Provider<
      List<EssentialSuggestion> Function(Map<String, EssentialReview>, DateTime)
    >((ref) {
      final profile = ref.watch(profileProvider);
      final inputs = EstimateInputs.fromProfile(profile);
      final purchases = ref.watch(purchaseHistoryProvider);
      final store = ref.watch(localStoreProvider);
      final cart = ref.watch(cartProvider);
      final products = {
        for (final product in ref.watch(productCatalogProvider).products)
          product.id: product,
      };
      final pantry = ref.watch(pantryProvider);
      final preferences = ref.watch(productPreferencesProvider);
      return (reviews, now) => suggestEssentials(
        rules: kEssentialRules,
        cart: cart,
        products: products,
        pantry: pantry,
        preferences: preferences,
        profile: profile,
        purchases: store.corruptKeys.contains(kPurchasesKey)
            ? const []
            : purchases,
        reviews: reviews,
        estimate: (id) => estimateFor(id, inputs),
        now: now,
      );
    });

final essentialSuggestionsProvider = Provider<List<EssentialSuggestion>>((ref) {
  return ref.watch(_reviewContextProvider)(
    ref.watch(essentialDecisionsProvider),
    ref.watch(planningTimeProvider),
  );
});
