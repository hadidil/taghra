import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../data/product_catalog.dart';
import '../../domain/shopping.dart';
import 'shopping_providers.dart';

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

class _PurchaseCard extends ConsumerWidget {
  const _PurchaseCard({required this.purchase});

  final Purchase purchase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(productCatalogProvider);
    String productName(String id) => catalog.byId(id).name;
    final p = purchase;
    final missing = p.itemsWithoutPrice;
    final actual = p.spent;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(formatDateTime(p.completedAt)),
        subtitle: Text(
          '${p.items.length} items · '
          '${missing == p.items.length
              ? 'Actual spending unknown'
              : actual == null
              ? 'Costs too large to total'
              : 'Prices entered: $actual'}'
          '${missing > 0 ? ' · $missing without a price' : ''}',
        ),
        children: [
          TextButton.icon(
            onPressed: () => context.push(
              Uri(
                path: '/shop/prepare',
                queryParameters: {'purchase': p.id},
              ).toString(),
            ),
            icon: const Icon(Icons.replay_outlined),
            label: const Text('Review a repeat shop'),
          ),
          for (final i in p.items)
            ListTile(
              title: Text(
                i.substituteName == null
                    ? productName(i.productId)
                    : '${i.substituteName} (instead of ${productName(i.productId)})',
              ),
              subtitle: Text(
                'Bought ${i.bought.format()}'
                '${i.bought != i.planned ? ' · planned ${i.planned.format()}' : ''}'
                '${i.notes.isEmpty ? '' : '\nNotes: ${i.notes}'}',
              ),
              trailing: Text(i.paid == null ? 'No price' : '${i.paid}'),
            ),
          if (p.notBoughtProductIds.isNotEmpty)
            ListTile(
              title: Text(
                'Not bought: ${p.notBoughtProductIds.map(productName).join(', ')}',
              ),
            ),
        ],
      ),
    );
  }
}
