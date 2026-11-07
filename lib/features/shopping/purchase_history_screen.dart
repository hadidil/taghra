import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/seed_products.dart';
import '../../domain/shopping.dart';
import 'shopping_providers.dart';

String _name(String productId) {
  final match = kSeedProducts.where((p) => p.id == productId);
  return match.isEmpty ? productId : match.first.name;
}

class PurchaseHistoryScreen extends ConsumerWidget {
  const PurchaseHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchases = ref.watch(purchaseHistoryProvider).reversed.toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Past shopping trips')),
      body: purchases.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No saved trips yet.\nFinish a shopping trip to see it here.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final p in purchases) _PurchaseCard(purchase: p)],
            ),
    );
  }
}

class _PurchaseCard extends StatelessWidget {
  const _PurchaseCard({required this.purchase});

  final Purchase purchase;

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    final missing = p.itemsWithoutPrice;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(formatDateTime(p.completedAt)),
        subtitle: Text(
          '${p.items.length} items · Prices you entered: ${p.spent}'
          '${missing > 0 ? ' · $missing without a price' : ''}',
        ),
        children: [
          for (final i in p.items)
            ListTile(
              title: Text(
                i.substituteName == null
                    ? _name(i.productId)
                    : '${i.substituteName} (instead of ${_name(i.productId)})',
              ),
              subtitle: Text(
                'Bought ${i.bought.format()}'
                '${i.bought != i.planned ? ' · planned ${i.planned.format()}' : ''}',
              ),
              trailing: Text(i.paid == null ? 'No price' : '${i.paid}'),
            ),
          if (p.notBoughtProductIds.isNotEmpty)
            ListTile(
              title: Text(
                'Not bought: ${p.notBoughtProductIds.map(_name).join(', ')}',
              ),
            ),
        ],
      ),
    );
  }
}
