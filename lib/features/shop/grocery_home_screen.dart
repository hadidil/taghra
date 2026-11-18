import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../../data/local_store.dart';
import '../budget/budget_providers.dart';
import '../budget/price_evidence.dart';
import '../cart/cart_provider.dart';
import '../cart/manual_item_sheet.dart';
import '../pantry/pantry_providers.dart';
import '../profile/profile_providers.dart';
import '../shopping/shopping_providers.dart';
import 'grocery_shortcuts.dart';
import 'current_selection.dart';
import 'product_preferences.dart';

class GroceryHomeScreen extends ConsumerWidget {
  const GroceryHomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final trip = ref.watch(activeTripProvider);
    final pantry = ref.watch(pantryProvider);
    final purchases = ref.watch(purchaseHistoryProvider);
    final budget = ref.watch(budgetSummaryProvider);
    final profile = ref.watch(profileProvider);
    final firstShop =
        profile.grocerySetup == null &&
        !profile.completedSetup &&
        cart.isEmpty &&
        trip == null &&
        pantry.isEmpty &&
        purchases.isEmpty &&
        ref.watch(currentSelectionProvider).isEmpty &&
        ref.watch(productPreferencesProvider).isEmpty;
    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Your groceries'),
          actions: const [GroceryShortcuts()],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (firstShop) ...[
              Text(
                'How would you like to shop?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => _startManual(context, ref),
                icon: const Icon(Icons.shopping_basket_outlined),
                label: const Text('Start shopping manually'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push('/home/setup'),
                icon: const Icon(Icons.checklist_outlined),
                label: const Text('Prepare a smart grocery cart'),
              ),
            ] else
              FilledButton.icon(
                onPressed: () => context.push('/shop/prepare'),
                icon: const Icon(Icons.checklist_outlined),
                label: const Text('Prepare my groceries'),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => showAddCartItem(context),
              icon: const Icon(Icons.add),
              label: const Text('Add grocery item'),
            ),
            for (final destination in groceryDestinations)
              Card(
                child: ListTile(
                  leading: Icon(destination.$3),
                  title: Text(destination.$2),
                  subtitle: destination.$1 == '/shop/cart'
                      ? Text('${cart.length} item(s) saved')
                      : destination.$1 == '/shop/trip'
                      ? Text(
                          trip == null
                              ? 'No trip in progress. Start from your cart.'
                              : '${trip.checkedCount} of ${trip.lines.length} in your basket. Continue your draft.',
                        )
                      : destination.$1 == '/shop/pantry'
                      ? Text('${pantry.length} recorded items')
                      : destination.$1 == '/shop/history'
                      ? Text('${purchases.length} confirmed trips')
                      : null,
                  onTap: () => context.push(destination.$1),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: const Text('Grocery budget'),
                subtitle: Text(
                  cart.isEmpty ? budget.mode.label : budgetStatusLabel(budget),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/budget'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startManual(BuildContext context, WidgetRef ref) async {
    String? message;
    try {
      final saved = await ref
          .read(profileProvider.notifier)
          .startManualShopping();
      if (!context.mounted) return;
      if (saved) {
        context.push('/shop/cart');
        return;
      }
      message = 'Use Retry in the save banner.';
    } on StorageFailure catch (error) {
      message = error.toString();
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
