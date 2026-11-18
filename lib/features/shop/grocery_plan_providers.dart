import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/planning_clock.dart';
import '../../data/essentials_catalog.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../data/quantity_rules.dart';
import '../../data/shopping_persistence.dart';
import '../../domain/cart_item.dart';
import '../../domain/grocery_plan.dart';
import '../../domain/quantity_engine.dart';
import '../../domain/units.dart';
import '../cart/cart_provider.dart';
import '../pantry/pantry_providers.dart';
import '../profile/profile_providers.dart';
import '../shopping/shopping_providers.dart';
import 'current_selection.dart';
import 'product_preferences.dart';
import 'selected_categories.dart';

typedef GroceryApproval = ({
  GrocerySuggestion suggestion,
  Quantity quantity,
  Unit unit,
  bool manuallySet,
});

final _groceryContextProvider =
    Provider<List<GrocerySuggestion> Function(GroceryPlanRequest, DateTime)>((
      ref,
    ) {
      final profile = ref.watch(profileProvider);
      final inputs = EstimateInputs.fromProfile(profile);
      final products = ref.watch(productCatalogProvider).products;
      final selected = visibleSelection(
        products,
        ref.watch(selectedCategoriesProvider),
        ref.watch(currentSelectionProvider),
      );
      final cart = ref.watch(cartProvider);
      final pantry = ref.watch(pantryProvider);
      final preferences = ref.watch(productPreferencesProvider);
      final history = ref.watch(purchaseHistoryProvider);
      final store = ref.watch(localStoreProvider);
      final selectedIds = {for (final product in selected) product.id};
      return (request, now) => proposeGroceries(
        catalog: products,
        profile: profile,
        selectedIds: selectedIds,
        preferences: preferences,
        cart: cart,
        purchases: store.corruptKeys.contains(kPurchasesKey)
            ? const []
            : history,
        pantry: pantry,
        essentialRules: kEssentialRules,
        estimateFor: (id) => estimateFor(id, inputs),
        request: request,
        now: now,
      );
    });

final grocerySuggestionsProvider = Provider.autoDispose
    .family<List<GrocerySuggestion>, GroceryPlanRequest>((ref, request) {
      ref.watch(planningTimeProvider);
      return ref.watch(_groceryContextProvider)(
        request,
        ref.watch(planningClockProvider)(),
      );
    });

final approveGroceryPlanProvider =
    Provider<Future<bool> Function(GroceryPlanRequest, List<GroceryApproval>)>((
      ref,
    ) {
      return (request, approvals) {
        final current = {
          for (final suggestion in ref.read(_groceryContextProvider)(
            request,
            ref.read(planningClockProvider)(),
          ))
            suggestion.product.id: suggestion,
        };
        final accepted = <CartItem>[];
        final consumed = <String>{};
        for (final approval in approvals) {
          final latest = current[approval.suggestion.product.id];
          if (latest == null ||
              latest.evidence != approval.suggestion.evidence ||
              (!approval.manuallySet && latest.quantity != approval.quantity)) {
            throw const FormatException(
              'The cart or planning evidence changed. Review the updated plan.',
            );
          }
          accepted.add(
            latest.cartDraft(
              approval.quantity,
              unit: approval.unit,
              manuallySet: approval.manuallySet,
            ),
          );
          if (latest.explicitlySelected) consumed.add(latest.product.id);
        }
        return ref
            .read(cartProvider.notifier)
            .approveGroceryAdditions(accepted, consumed);
      };
    });
