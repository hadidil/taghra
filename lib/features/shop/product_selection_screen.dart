import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/product_catalog.dart';
import '../../data/local_store.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import '../cart/cart_provider.dart';
import '../cart/manual_item_sheet.dart';
import 'current_selection.dart';
import 'grocery_shortcuts.dart';
import 'selected_categories.dart';

class ProductSelectionScreen extends ConsumerStatefulWidget {
  const ProductSelectionScreen({super.key, this.planning = false});

  final bool planning;
  @override
  ConsumerState<ProductSelectionScreen> createState() =>
      _ProductSelectionScreenState();
}

class _ProductSelectionScreenState
    extends ConsumerState<ProductSelectionScreen> {
  String _query = '';
  bool _saving = false;
  String? _error;

  Future<void> _add(List<Product> candidates) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    String? message;
    try {
      final saved = await ref
          .read(cartProvider.notifier)
          .addSelectedProducts(candidates);
      if (!mounted) return;
      if (saved) {
        FocusScope.of(context).unfocus();
        context.push('/shop/cart');
      } else {
        message =
            'Use Retry in the save banner to save the selected groceries.';
      }
    } on StorageFailure catch (error) {
      message = error.toString();
    } on FormatException catch (error) {
      message = error.message;
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _error = message;
      });
    }
  }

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
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(error),
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: candidates.isEmpty || _saving
                    ? null
                    : widget.planning
                      ? () {
                          FocusScope.of(context).unfocus();
                          context.push('/shop/prepare?selection=1');
                        }
                    : () => _add(candidates),
                child: Text(
                  _saving
                      ? 'Saving?'
                      : widget.planning
                      ? 'Review ${candidates.length} selected'
                      : 'Add ${candidates.length} to cart',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
