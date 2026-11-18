import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/product_catalog.dart';
import '../../data/save_coordinator.dart';
import '../../domain/category.dart';
import '../cart/cart_provider.dart';
import '../cart/manual_item_sheet.dart';
import 'current_selection.dart';
import 'grocery_shortcuts.dart';
import 'selected_categories.dart';

class ProductSelectionScreen extends ConsumerStatefulWidget {
  const ProductSelectionScreen({super.key});
  @override
  ConsumerState<ProductSelectionScreen> createState() =>
      _ProductSelectionScreenState();
}

class _ProductSelectionScreenState
    extends ConsumerState<ProductSelectionScreen> {
  String _query = '';
  bool _saving = false;
  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(selectedCategoriesProvider);
    final catalog = ref.watch(productCatalogProvider);
    final selected = ref.watch(currentSelectionProvider);
    final cart = ref.watch(cartProvider);
    final inCart = {for (final item in cart) item.productId};
    final candidates = visibleSelection(
      catalog.products,
      categories,
      selected,
    ).where((product) => !inCart.contains(product.id)).toList();
    final sections = <Widget>[];
    for (final category in kCategories.where(
      (c) => categories.isEmpty || categories.contains(c.id),
    )) {
      final products = catalog.products.where(
        (p) => p.categoryId == category.id && p.matches(_query),
      );
      if (products.isEmpty) continue;
      sections.add(
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            category.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      );
      for (final product in products) {
        final existing = cart.where((i) => i.productId == product.id);
        sections.add(
          Card(
            child: Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(product.name),
                    subtitle: Text(
                      inCart.contains(product.id)
                          ? 'In cart: ${existing.first.quantityLabel}'
                          : 'Buy in ${product.defaultUnit.label}',
                    ),
                    value:
                        inCart.contains(product.id) ||
                        selected.contains(product.id),
                    onChanged: inCart.contains(product.id)
                        ? null
                        : (_) => ref
                              .read(currentSelectionProvider.notifier)
                              .toggle(product.id),
                  ),
                ),
                IconButton(
                  tooltip: inCart.contains(product.id)
                      ? 'Edit ${product.name}'
                      : 'Set quantity for ${product.name}',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => showManualItemSheet(
                    context,
                    product: product,
                    item: existing.isEmpty ? null : existing.first,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose groceries'),
        actions: const [GroceryShortcuts()],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Choose items for this cart. Saved preferences are not changed.',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('product-search'),
              onChanged: (value) => setState(() => _query = value),
              decoration: const InputDecoration(
                labelText: 'Search products and multilingual aliases',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => showAddCartItem(context),
            icon: const Icon(Icons.add),
            label: const Text('Add custom item or pack variant'),
          ),
          Expanded(
            child: sections.isEmpty
                ? const Center(child: Text('No products found.'))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: sections,
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: candidates.isEmpty || _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          ref
                              .read(cartProvider.notifier)
                              .addProducts(candidates);
                          try {
                            await ref.read(saveCoordinatorProvider).flush();
                            if (!context.mounted) return;
                            ref
                                .read(currentSelectionProvider.notifier)
                                .removeAll(candidates.map((p) => p.id));
                            await ref.read(saveCoordinatorProvider).flush();
                            if (context.mounted) context.push('/shop/cart');
                          } catch (_) {
                            /* The global save banner owns retry and recovery. */
                          }
                          if (mounted) setState(() => _saving = false);
                        },
                  child: Text(
                    _saving ? 'Saving...' : 'Add ${candidates.length} to cart',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
