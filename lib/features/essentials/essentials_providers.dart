import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/essentials_catalog.dart';
import '../../domain/essential.dart';
import '../cart/cart_provider.dart';

/// Answers for this check only. Not saved as long-term preferences.
class EssentialDecisions extends Notifier<Map<String, EssentialDecision>> {
  @override
  Map<String, EssentialDecision> build() => {};

  void set(String productId, EssentialDecision decision) {
    state = {...state, productId: decision};
  }

  void reset(String productId) {
    state = {...state}..remove(productId);
  }
}

final essentialDecisionsProvider =
    NotifierProvider<EssentialDecisions, Map<String, EssentialDecision>>(
      EssentialDecisions.new,
    );

final essentialSuggestionsProvider = Provider<List<EssentialSuggestion>>((ref) {
  final cart = ref.watch(cartProvider);
  return suggestEssentials(
    cartProductIds: {for (final i in cart) i.productId},
    decisions: ref.watch(essentialDecisionsProvider),
    rules: kEssentialRules,
  );
});
