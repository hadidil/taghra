import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/essentials_catalog.dart';
import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../domain/essential.dart';
import '../cart/cart_provider.dart';

/// Answers for this check only. Not long-term preference learning.
class EssentialDecisions extends Notifier<Map<String, EssentialDecision>> {
  @override
  Map<String, EssentialDecision> build() =>
      loadEssentialDecisions(ref.read(localStoreProvider));

  void _set(Map<String, EssentialDecision> next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    ref
        .read(saveCoordinatorProvider)
        .save(() => saveEssentialDecisions(store, next));
  }

  void set(String productId, EssentialDecision decision) {
    _set({...state, productId: decision});
  }

  void reset(String productId) {
    _set({...state}..remove(productId));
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
