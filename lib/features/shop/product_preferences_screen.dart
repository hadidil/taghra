import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/product_catalog.dart';
import '../../domain/product.dart';
import '../../domain/product_preference.dart';
import 'product_preferences.dart';

class ProductPreferencesScreen extends ConsumerWidget {
  const ProductPreferencesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(productPreferencesProvider);
    final products = ref.watch(productCatalogProvider).products;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved product preferences')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'These are long-term preferences. Manual shopping never changes them automatically.',
          ),
          for (final product in products)
            _ProductRow(product: product, preference: preferences[product.id]),
        ],
      ),
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.product, required this.preference});

  final Product product;
  final ProductPreference? preference;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        minVerticalPadding: 12,
        title: Text(product.name),
        subtitle: Text(preference?.label ?? 'Not set'),
        trailing: preference == null
            ? const Icon(Icons.chevron_right)
            : const Icon(Icons.check_circle, color: TaghraColors.sage),
        onTap: () => _openSheet(context, ref),
      ),
    );
  }

  void _openSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                product.name,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final option in ProductPreference.values)
              ListTile(
                title: Text(option.label),
                trailing: option == preference
                    ? const Icon(Icons.check, color: TaghraColors.sage)
                    : null,
                onTap: () {
                  ref
                      .read(productPreferencesProvider.notifier)
                      .set(product.id, option);
                  Navigator.pop(sheetContext);
                },
              ),
            ListTile(
              title: const Text('Clear (not set)'),
              onTap: () {
                ref.read(productPreferencesProvider.notifier).clear(product.id);
                Navigator.pop(sheetContext);
              },
            ),
          ],
        ),
      ),
    );
  }
}
