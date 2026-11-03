import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/seed_products.dart';
import '../../domain/cart_item.dart';
import '../../domain/category.dart';
import 'cart_provider.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(cartProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Your cart')),
      body: items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your cart is empty.\nChoose products in Shop and add them here.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const _BudgetBanner(),
                for (final c in kCategories) ..._section(context, c, items),
              ],
            ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    Category c,
    List<CartItem> items,
  ) {
    final inCategory = items
        .where((i) => productById(i.productId).categoryId == c.id)
        .toList();
    if (inCategory.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(c.name, style: Theme.of(context).textTheme.titleMedium),
      ),
      for (final i in inCategory) _CartRow(item: i),
    ];
  }
}

class _BudgetBanner extends StatelessWidget {
  const _BudgetBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TaghraColors.sage.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline, color: TaghraColors.sage),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Budget check pending. There are no verified prices yet, '
              'so no total is shown.',
            ),
          ),
        ],
      ),
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = productById(item.productId);
    final cart = ref.read(cartProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(product.name, style: textTheme.titleMedium),
                ),
                IconButton(
                  tooltip: 'Remove ${product.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    final removed = cart.remove(product.id);
                    if (removed == null) return;
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('${product.name} removed'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () =>
                                cart.restore(removed.item, removed.index),
                          ),
                        ),
                      );
                  },
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Decrease ${product.name}',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => cart.decrease(product.id),
                ),
                SizedBox(
                  width: 96,
                  child: Text(
                    item.quantity.format(),
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Increase ${product.name}',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () => cart.increase(product.id),
                ),
                const Spacer(),
                PopupMenuButton<ItemPriority>(
                  tooltip: 'Change priority of ${product.name}',
                  initialValue: item.priority,
                  onSelected: (p) => cart.setPriority(product.id, p),
                  itemBuilder: (_) => [
                    for (final p in ItemPriority.values)
                      PopupMenuItem(value: p, child: Text(p.label)),
                  ],
                  child: Chip(label: Text(item.priority.label)),
                ),
                const SizedBox(width: 8),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(_rationale(item), style: textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }

  String _rationale(CartItem item) {
    final edited = item.quantityEdited ? 'Edited by you. ' : '';
    final low = item.rangeLow;
    final high = item.rangeHigh;
    if (low == null || high == null) {
      return '${edited}No starting estimate yet. Set your own quantity.';
    }
    final range = low == high
        ? low.format()
        : '${low.format()} – ${high.format()}';
    return '${edited}Placeholder estimate for 2 people: $range. Not verified.';
  }
}
