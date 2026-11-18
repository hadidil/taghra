import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../../data/quantity_rules.dart';
import '../../data/product_catalog.dart';
import '../../data/local_store.dart';
import '../../domain/cart_item.dart';
import '../../domain/category.dart';
import '../../domain/quantity_engine.dart';
import '../../domain/product.dart';
import '../../domain/units.dart';
import '../budget/budget_providers.dart';
import '../budget/price_entry_sheet.dart';
import '../budget/price_evidence.dart';
import '../essentials/essentials_entry_card.dart';
import '../pantry/pantry_entry_card.dart';
import '../pantry/pantry_hint.dart';
import '../profile/profile_providers.dart';
import '../profile/restriction_warnings.dart';
import '../shopping/shopping_entry_card.dart';
import 'cart_provider.dart';
import 'manual_item_sheet.dart';
import 'quantity_editor.dart';
import '../shop/grocery_shortcuts.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final items = ref.watch(cartProvider);

    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Your cart'),
          actions: const [GroceryShortcuts()],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showAddCartItem(context),
          icon: const Icon(Icons.add),
          label: const Text('Add item'),
        ),
        body: items.isEmpty
            ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: const [
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Your cart is empty.\nTap Add item or browse groceries in Shop.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  ShoppingEntryCard(),
                  PantryEntryCard(),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  const _BudgetBanner(),
                  const EssentialsEntryCard(),
                  const ShoppingEntryCard(),
                  const PantryEntryCard(),
                  const RestrictionNotice(),
                  for (final c in kCategories)
                    ..._section(context, ref, c, items),
                ],
              ),
      ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    WidgetRef ref,
    Category c,
    List<CartItem> items,
  ) {
    final inCategory = items
        .where(
          (i) =>
              (i.categoryId ??
                  ref
                      .read(productCatalogProvider)
                      .byId(i.productId)
                      .categoryId) ==
              c.id,
        )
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

class _BudgetBanner extends ConsumerWidget {
  const _BudgetBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(budgetSummaryProvider);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: Text(budgetStatusLabel(summary)),
        subtitle: Text(budgetEvidenceText(summary)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/budget'),
      ),
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final product = ref.read(productCatalogProvider).byId(item.productId);
    final cart = ref.read(cartProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final line = ref.watch(budgetSummaryProvider).lineFor(item.productId);
    final inputs = EstimateInputs.fromProfile(ref.watch(profileProvider));
    final candidate = estimateFor(item.productId, inputs);
    final estimate = item.rangeLow == null ? null : candidate;
    final target = estimate?.preferredQuantity(item.priority);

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
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Decrease ${product.name}',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: product.accepts(item.quantity)
                      ? () => cart.decrease(product.id)
                      : null,
                ),
                Tooltip(
                  message: 'Edit quantity for ${product.name}',
                  child: TextButton(
                    onPressed: product.isUnavailable
                        ? null
                        : () => _editQuantity(context, cart, product),
                    child: Text(
                      item.quantityLabel,
                      textAlign: TextAlign.center,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Increase ${product.name}',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: product.accepts(item.quantity)
                      ? () => cart.increase(product.id)
                      : null,
                ),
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
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                _estimateText(item, estimate),
                style: textTheme.bodySmall,
              ),
            ),
            if (!item.quantityEdited &&
                target != null &&
                target != item.quantity)
              TextButton(
                onPressed: () => _useEstimate(context, cart, target),
                child: Text(
                  'Use estimated ${target.format(unit: item.displayUnit)}',
                ),
              ),
            ProductRestrictionWarnings(product: product),
            if (item.notes.isNotEmpty) Text('Notes: ${item.notes}'),
            if (!product.accepts(item.quantity))
              const Text(
                'Legacy unit needs review. Your original quantity is preserved; edit the item to choose a compatible unit.',
              ),
            if (product.packContents != null)
              Text(
                'One pack: ${product.packContents!.format()} (user-entered)',
              ),
            TextButton.icon(
              onPressed: () =>
                  showManualItemSheet(context, product: product, item: item),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit quantity, notes and category'),
            ),
            PantryHint(item: item),
            if (line != null && line.needsPackReview)
              TextButton(
                onPressed: () => _saveAmount(
                  context,
                  () => ref.read(approveWholePackProvider)(line),
                ),
                child: Text(
                  'Use ${line.selected!.purchasable.format()} to buy whole packs',
                ),
              ),

            Padding(
              padding: const EdgeInsets.only(right: 4, top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lineEvidenceText(line),
                      style: textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: product.accepts(item.quantity)
                        ? () => showPriceEntrySheet(context, product, item)
                        : null,
                    child: Text(
                      line != null && line.cost != null
                          ? 'Update price'
                          : 'Enter price',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editQuantity(
    BuildContext context,
    Cart cart,
    Product product,
  ) async {
    final edit = await showQuantityEditor(
      context,
      product: product,
      quantity: item.quantity,
      unit: item.displayUnit,
      action: 'Save quantity',
    );
    if (!context.mounted || edit == null) return;
    await _saveAmount(
      context,
      () => cart.approveQuickQuantity(item, edit.quantity, edit.unit),
    );
  }

  String _estimateText(CartItem item, QuantityEstimate? e) {
    final edited = item.quantityEdited ? 'Edited by you. ' : '';
    if (e == null) {
      return '${edited}No starting estimate yet. Set your own quantity.';
    }
    final range = e.low == e.high
        ? e.low.format()
        : '${e.low.format()} – ${e.high.format()}';
    final priority = item.priority == ItemPriority.essential
        ? ' Essential priority uses the high end.'
        : item.priority == ItemPriority.optional
        ? ' Optional priority uses the low end.'
        : '';
    return '${edited}Estimate: $range (${e.confidence.label}). ${e.explanation}$priority';
  }

  Future<void> _useEstimate(BuildContext context, Cart cart, Quantity target) =>
      _saveAmount(context, () => cart.approveEstimate(item, target));

  Future<void> _saveAmount(
    BuildContext context,
    Future<bool> Function() save,
  ) async {
    String message;
    try {
      final saved = await save();
      message = saved
          ? 'Cart quantity updated.'
          : 'Use Retry in the save banner.';
    } on FormatException catch (error) {
      message = error.message;
    } on StorageFailure catch (error) {
      message = error.toString();
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
