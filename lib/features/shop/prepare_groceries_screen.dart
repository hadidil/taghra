import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../domain/budget.dart';
import '../../domain/grocery_plan.dart';
import '../../domain/pantry.dart';
import '../budget/budget_providers.dart';
import '../budget/price_evidence.dart';
import '../cart/cart_provider.dart';
import '../cart/quantity_editor.dart';
import '../profile/restriction_warnings.dart';
import '../profile/profile_providers.dart';
import 'grocery_plan_providers.dart';

class PrepareGroceriesScreen extends ConsumerStatefulWidget {
  const PrepareGroceriesScreen({super.key, required this.request});

  final GroceryPlanRequest request;

  @override
  ConsumerState<PrepareGroceriesScreen> createState() =>
      _PrepareGroceriesScreenState();
}

class _PrepareGroceriesScreenState
    extends ConsumerState<PrepareGroceriesScreen> {
  final _included = <String, bool>{};
  final _edits = <String, EnteredQuantity>{};
  bool _saving = false;
  String? _error;

  Future<void> _edit(GrocerySuggestion suggestion) async {
    final id = suggestion.product.id;
    final previous = _edits[id];
    final edit = await showQuantityEditor(
      context,
      product: suggestion.product,
      quantity: previous?.quantity ?? suggestion.quantity,
      unit: previous?.unit,
    );
    if (!mounted || edit == null) return;
    setState(() {
      _edits[id] = edit;
      _included[id] = true;
    });
  }

  Future<void> _apply(List<GroceryApproval> proposed) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ref.read(approveGroceryPlanProvider)(
        widget.request,
        proposed,
      );
      if (!mounted) return;
      if (saved) {
        context.go('/shop/cart');
        return;
      }
      _error = 'Use Retry in the save banner. Your cart opens from Home.';
    } on StorageFailure catch (error) {
      _error = error.toString();
    } on FormatException catch (error) {
      _error = error.message;
      ref.invalidate(grocerySuggestionsProvider(widget.request));
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = ref.watch(grocerySuggestionsProvider(widget.request));
    final existing = ref.watch(cartProvider);
    final hasHousehold = ref.watch(profileProvider).completedSetup;
    final approvals = <GroceryApproval>[];
    final priceDrafts = [
      for (final suggestion in suggestions)
        if ((_edits[suggestion.product.id]?.quantity ?? suggestion.quantity)
            case final amount?)
          suggestion.cartDraft(
            amount,
            unit:
                _edits[suggestion.product.id]?.unit ??
                suggestion.product.defaultUnit,
            manuallySet: _edits.containsKey(suggestion.product.id),
          ),
    ];
    final evidence = ref
        .watch(budgetInputsProvider)
        .calculate(ref.watch(planningClockProvider)(), cart: priceDrafts);
    for (final entry in suggestions) {
      final id = entry.product.id;
      final edit = _edits[id];
      final amount = edit?.quantity ?? entry.quantity;
      if (amount != null && (_included[id] ?? entry.includedByDefault)) {
        approvals.add((
          suggestion: entry,
          quantity: amount,
          unit: edit?.unit ?? entry.product.defaultUnit,
          manuallySet: edit != null,
        ));
      }
    }

    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.request.purchaseId == null
                ? 'Prepare my groceries'
                : 'Review a repeat shop',
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Text(
                    existing.isEmpty
                        ? 'Review the products and provisional quantities for this shop.'
                        : '${existing.length} saved cart items will be kept with their current quantities.',
                  ),
                  const RestrictionNotice(),
                  if (!hasHousehold && widget.request.purchaseId == null)
                    TextButton(
                      onPressed: () => context.push('/home/setup'),
                      child: const Text('Quick household setup'),
                    ),
                  if (widget.request.purchaseId == null)
                    TextButton.icon(
                      onPressed: () => context.push('/shop?plan=1'),
                      icon: const Icon(Icons.category_outlined),
                      label: const Text('Choose categories and products'),
                    ),
                  if (suggestions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'There are no new suggestions. Choose products or keep shopping from your saved cart.',
                      ),
                    ),
                  for (final suggestion in suggestions)
                    _row(suggestion, evidence.lineFor(suggestion.product.id)),
                  if (_error case final error?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (existing.isNotEmpty)
                      TextButton(
                        onPressed: () => context.push('/shop/cart'),
                        child: const Text('Open saved cart'),
                      ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: approvals.isEmpty || _saving
                          ? null
                          : () => _apply(approvals),
                      child: Text(
                        _saving
                            ? 'Saving cart…'
                            : 'Approve and add ${approvals.length}',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(GrocerySuggestion suggestion, LineCost? price) {
    final id = suggestion.product.id;
    final edit = _edits[id];
    final quantity = edit?.quantity ?? suggestion.quantity;
    final adjustment = suggestion.adjustment;
    final estimate = suggestion.estimate;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckboxListTile(
            key: ValueKey('plan-$id'),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(suggestion.product.name),
            subtitle: Text(
              quantity?.format(unit: edit?.unit) ?? 'Quantity needed',
            ),
            value:
                quantity != null &&
                (_included[id] ?? suggestion.includedByDefault),
            onChanged: quantity == null || _saving
                ? null
                : (value) => setState(() => _included[id] = value ?? false),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(suggestion.source),
                if (estimate != null)
                  Text(
                    'Provisional estimate ${estimate.low.format()} to ${estimate.high.format()}. ${estimate.explanation}',
                  ),
                if (adjustment != null)
                  Text(
                    adjustment.coversEstimate
                        ? 'Confirmed pantry stock covers the estimate. Select only if you want to buy it.'
                        : 'After ${adjustment.stock.format()} confirmed stock: ${adjustment.netLow.format()} to ${adjustment.netHigh.format()}.',
                  ),
                if (adjustment == null)
                  Text(_stockMessage(suggestion.stockUse)),
                if (suggestion.avoided) const Text('Saved preference: avoid.'),
                ProductRestrictionWarnings(product: suggestion.product),
                if (price != null) Text(lineEvidenceText(price)),
                TextButton(
                  onPressed: _saving ? null : () => _edit(suggestion),
                  child: Text('Set amount for ${suggestion.product.name}'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _stockMessage(PantryUse use) => switch (use) {
    PantryUse.usable => 'Confirmed stock is available.',
    PantryUse.outOfStock => 'Pantry is marked out.',
    PantryUse.lowStock =>
      'Pantry is marked low. Confirm the amount before deducting it.',
    PantryUse.stale => 'Pantry confirmation is out of date.',
    PantryUse.expired => 'Pantry best-before date has passed.',
    PantryUse.incompatible => 'Pantry stock uses an incompatible unit.',
    _ => 'Pantry amount is unknown.',
  };
}
