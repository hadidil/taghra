import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/seed_products.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import '../../domain/product_preference.dart';
import 'product_preferences.dart';
import 'selected_categories.dart';

import 'package:go_router/go_router.dart';

import '../cart/cart_provider.dart';

class ProductSelectionScreen extends ConsumerStatefulWidget {
  const ProductSelectionScreen({super.key});

  @override
  ConsumerState<ProductSelectionScreen> createState() =>
      _ProductSelectionScreenState();
}

class _ProductSelectionScreenState
    extends ConsumerState<ProductSelectionScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final selectedCats = ref.watch(selectedCategoriesProvider);
    final prefs = ref.watch(productPreferencesProvider);
    final candidates = kSeedProducts.where((p) {
      final pref = prefs[p.id];
      return pref == ProductPreference.buyRegularly ||
          pref == ProductPreference.buyOccasionally;
    }).toList();
    final sections = <Widget>[];
    for (final c in kCategories.where((c) => selectedCats.contains(c.id))) {
      final products = kSeedProducts
          .where((p) => p.categoryId == c.id && p.matches(_query))
          .toList();
      if (products.isEmpty) continue;
      sections.add(_SectionHeader(c.name));
      for (final p in products) {
        sections.add(_ProductRow(product: p, preference: prefs[p.id]));
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Choose your products')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search: English, Français, العربية, Darija',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: TaghraColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: TaghraColors.border),
                ),
              ),
            ),
          ),
          Expanded(
            child: sections.isEmpty
                ? const Center(child: Text('No products found.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: sections,
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: candidates.isEmpty
                      ? null
                      : () {
                          ref
                              .read(cartProvider.notifier)
                              .addProducts(candidates);
                          context.push('/shop/cart');
                        },
                  child: Text('Add ${candidates.length} to cart'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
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
