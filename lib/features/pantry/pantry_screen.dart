import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../data/product_catalog.dart';
import '../../domain/pantry.dart';
import '../../domain/product.dart';
import 'pantry_item_sheet.dart';
import 'pantry_providers.dart';

class PantryScreen extends ConsumerWidget {
  const PantryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final pantry = ref.watch(pantryProvider);
    final now = DateTime.now();
    final items = pantry.values.toList()
      ..sort(
        (a, b) => ref
            .read(productCatalogProvider)
            .byId(a.productId)
            .name
            .compareTo(ref.read(productCatalogProvider).byId(b.productId).name),
      );

    return Scaffold(
      appBar: AppBar(title: const Text('Your pantry')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _pickProduct(context),
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          const Text(
            'Only what you confirm is counted. Products not listed here have '
            'unknown stock, which is not the same as zero. Nothing is ever '
            'used up automatically.',
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text(
                'Nothing recorded yet. Tap Add item to record something you '
                'have checked.',
              ),
            )
          else
            for (final item in items) _PantryCard(item: item, now: now),
        ],
      ),
    );
  }

  Future<void> _pickProduct(BuildContext context) async {
    final product = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ProductPicker(),
    );
    if (product != null && context.mounted) {
      await showPantryItemSheet(context, product);
    }
  }
}

class _PantryCard extends ConsumerWidget {
  const _PantryCard({required this.item, required this.now});

  final PantryItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final product = ref.read(productCatalogProvider).byId(item.productId);
    final textTheme = Theme.of(context).textTheme;
    final needsReconfirm = item.level != StockLevel.out && !item.isFresh(now);

    final lines = <String>[
      if (item.level != StockLevel.out)
        item.quantity?.format() ?? 'Amount not recorded',
      'Confirmed ${agoText(item.confirmedAt, now)} '
          '${item.source == PantrySource.manual ? 'by you' : 'from a shopping trip'}',
      if (item.bestBefore != null)
        'Best before ${formatDate(item.bestBefore!)} (entered by you)'
            '${item.isExpired(now) ? ' · date has passed' : ''}',
      if (needsReconfirm)
        'Confirmed a while ago. Re-confirm before relying on it.',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showPantryItemSheet(context, product),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(product.name, style: textTheme.titleMedium),
                  ),
                  Chip(label: Text(item.level.label)),
                ],
              ),
              const SizedBox(height: 4),
              Text(lines.join('\n'), style: textTheme.bodySmall),
              if (needsReconfirm)
                TextButton(
                  onPressed: () => ref
                      .read(pantryProvider.notifier)
                      .reconfirm(item.productId, DateTime.now()),
                  child: const Text('Still have it'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductPicker extends ConsumerStatefulWidget {
  const _ProductPicker();

  @override
  ConsumerState<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends ConsumerState<_ProductPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final matches = ref
        .watch(productCatalogProvider)
        .products
        .where((p) => p.matches(_query))
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search: English, Français, العربية, Darija',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('No products found.'))
                  : ListView(
                      children: [
                        for (final p in matches)
                          ListTile(
                            title: Text(p.name),
                            onTap: () => Navigator.of(context).pop(p),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
