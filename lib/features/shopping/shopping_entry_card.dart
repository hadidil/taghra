import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/product_catalog.dart';
import '../budget/budget_providers.dart';
import '../cart/cart_provider.dart';
import 'shopping_providers.dart';

class ShoppingEntryCard extends ConsumerWidget {
  const ShoppingEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    final cartEmpty = ref.watch(cartProvider).isEmpty;
    final pastTrips = ref.watch(purchaseHistoryProvider).length;
    final catalog = ref.watch(productCatalogProvider);
    final invalidUnits = ref
        .watch(cartProvider)
        .any((item) => !catalog.byId(item.productId).accepts(item.quantity));
    final packReview = ref
        .watch(budgetSummaryProvider)
        .lines
        .any((line) => line.needsPackReview);
    final canStart =
        trip != null || (!cartEmpty && !invalidUnits && !packReview);

    final String subtitle;
    if (trip != null) {
      subtitle =
          '${trip.checkedCount} of ${trip.lines.length} in your basket. '
          'Cart changes made now will not change this trip.';
    } else if (invalidUnits) {
      subtitle = 'Review legacy quantities and units in your cart first.';
    } else if (packReview) {
      subtitle = 'Review whole-pack quantities in your cart first. Your requested amounts have not been changed.';
    } else if (cartEmpty) {
      subtitle = 'Add items to your cart first.';
    } else {
      subtitle = 'Tick items off, enter what you pay, and save a record.';
    }

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(
              Icons.shopping_bag_outlined,
              color: TaghraColors.sage,
            ),
            title: Text(trip == null ? 'Start shopping' : 'Continue shopping'),
            subtitle: Text(subtitle),
            trailing: const Icon(Icons.chevron_right),
            enabled: canStart,
            onTap: canStart
                ? () {
                    if (trip == null) {
                      ref.read(activeTripProvider.notifier).start();
                    }
                    context.push('/shop/trip');
                  }
                : null,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.history, color: TaghraColors.sage),
            title: const Text('Past shopping trips'),
            subtitle: Text(
              pastTrips == 0 ? 'None saved yet.' : '$pastTrips saved',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/shop/history'),
          ),
        ],
      ),
    );
  }
}
