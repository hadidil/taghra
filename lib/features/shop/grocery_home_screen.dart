import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../budget/budget_providers.dart';
import '../budget/price_evidence.dart';
import '../cart/cart_provider.dart';
import '../cart/manual_item_sheet.dart';
import '../pantry/pantry_providers.dart';
import '../shopping/shopping_providers.dart';
import 'grocery_shortcuts.dart';

class GroceryHomeScreen extends ConsumerWidget {
  const GroceryHomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final trip = ref.watch(activeTripProvider);
    final pantry = ref.watch(pantryProvider);
    final purchases = ref.watch(purchaseHistoryProvider);
    final budget = ref.watch(budgetSummaryProvider);
    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Your groceries'),
          actions: const [GroceryShortcuts()],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Shop manually, with or without household preferences. Your drafts stay on this device.',
            ),
            const SizedBox(height: 12),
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
}
