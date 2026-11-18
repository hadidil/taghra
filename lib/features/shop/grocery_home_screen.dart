import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../cart/cart_provider.dart';
import '../cart/manual_item_sheet.dart';
import '../shopping/shopping_providers.dart';
import 'grocery_shortcuts.dart';

class GroceryHomeScreen extends ConsumerWidget {
  const GroceryHomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final trip = ref.watch(activeTripProvider);
    return Scaffold(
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
                    : null,
                onTap: () => context.push(destination.$1),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
        ],
      ),
    );
  }
}
