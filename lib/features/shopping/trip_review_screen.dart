import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/planning_refresh.dart';
import '../../core/planning_clock.dart';
import '../../data/product_catalog.dart';
import '../../data/purchase_completion.dart';
import '../cart/cart_provider.dart';
import '../../domain/shopping.dart';
import '../../domain/pantry.dart';
import '../pantry/pantry_providers.dart';
import 'shopping_providers.dart';

class TripReviewScreen extends ConsumerStatefulWidget {
  const TripReviewScreen({super.key});

  @override
  ConsumerState<TripReviewScreen> createState() => _TripReviewScreenState();
}

class _TripReviewScreenState extends ConsumerState<TripReviewScreen> {
  bool _removeFromCart = true;
  bool _saving = false;

  // Off by default. Nothing is assumed to be in stock unless chosen.
  bool _addToPantry = false;
  final _skipPantry = <String>{};

  @override
  Widget build(BuildContext context) {
    ref.watch(productCatalogProvider);
    final trip = ref.watch(activeTripProvider);
    if (trip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review your trip')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No shopping trip in progress.'),
              TextButton(
                onPressed: () => context.go('/shop/history'),
                child: const Text('View saved purchases'),
              ),
            ],
          ),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final bought = trip.lines.where((l) => l.checked).toList();
    final notBought = trip.lines.where((l) => !l.checked).toList();
    final fullyBought = bought.where((l) => l.isFullyBought).length;
    ref.watch(planningTimeProvider);
    final transfers = previewTripPantry(
      trip,
      ref.watch(pantryProvider),
      ref.watch(planningClockProvider)(),
    );
    final selectedTransfers = _addToPantry
        ? transfers
              .where((transfer) => !_skipPantry.contains(transfer.productId))
              .toList()
        : <PantryTransfer>[];
    final missing = trip.checkedWithoutPrice;
    final cart = ref.watch(cartProvider);
    final changed = bought
        .where(
          (line) =>
              line.isFullyBought &&
              cart.any(
                (item) =>
                    item.productId == line.productId &&
                    !matchesTripRevision(item, line),
              ),
        )
        .toList();

    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(title: const Text('Review your trip')),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  const Text(
                    'Check what you actually bought. Nothing is saved until '
                    'you confirm.',
                  ),
                  const SizedBox(height: 12),
                  for (final l in bought) _ReviewRow(line: l),
                  if (notBought.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Not in your basket: '
                        '${notBought.map((l) => ref.read(productCatalogProvider).byId(l.productId).name).join(', ')}. '
                        'These stay in your cart.',
                        style: textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            !trip.hasAnyPrice
                                ? 'Actual spending unknown.'
                                : trip.spent == null
                                ? 'The recorded costs are too large to total.'
                                : 'Total of the prices you entered: ${trip.spent}',
                            style: textTheme.titleMedium,
                          ),
                          if (missing > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${missing == 1 ? '1 item has' : '$missing items have'} '
                                'no price entered. The real total is unknown '
                                'and may be higher.',
                                style: textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (_removeFromCart && changed.isNotEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Cart changes to keep: ${changed.map((line) => ref.read(productCatalogProvider).byId(line.productId).name).join(', ')}. '
                          'These items were edited after this trip began, or have a legacy snapshot. '
                          'Finishing will keep their current quantities and choices in your cart.',
                        ),
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Remove unchanged, fully bought items from my cart',
                    ),
                    subtitle: Text(
                      '$fullyBought item(s). Partial, substituted and unticked '
                      'items always stay in your cart.',
                    ),
                    value: _removeFromCart,
                    onChanged: (v) => setState(() => _removeFromCart = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Add what I bought to my pantry'),
                    subtitle: Text(
                      transfers.isEmpty
                          ? 'Only purchases of the original products can be transferred.'
                          : '${transfers.length} eligible purchased items. Review the proposed amounts.',
                    ),
                    value: _addToPantry,
                    onChanged: transfers.isEmpty || _saving
                        ? null
                        : (v) => setState(() => _addToPantry = v),
                  ),
                  if (_addToPantry)
                    for (final transfer in transfers)
                      CheckboxListTile(
                        key: ValueKey('transfer-${transfer.productId}'),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          ref
                              .read(productCatalogProvider)
                              .byId(transfer.productId)
                              .name,
                        ),
                        subtitle: Text(
                          transfer.combinesStock
                              ? '${transfer.previous!.quantity!.format()} in pantry + ${transfer.bought.format()} bought → ${transfer.total.format()}.'
                              : transfer.previous == null
                              ? 'Record ${transfer.bought.format()} bought.'
                              : 'Replace the previous stock entry with ${transfer.bought.format()} bought.',
                        ),
                        value: !_skipPantry.contains(transfer.productId),
                        onChanged: _saving
                            ? null
                            : (selected) => setState(() {
                                if (selected == true) {
                                  _skipPantry.remove(transfer.productId);
                                } else {
                                  _skipPantry.add(transfer.productId);
                                }
                              }),
                      ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: bought.isEmpty || _saving
                        ? null
                        : () => _confirm(selectedTransfers),
                    child: Text(
                      _saving
                          ? 'Saving purchase…'
                          : 'Confirm and save purchase record',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirm(List<PantryTransfer> transfers) async {
    setState(() => _saving = true);
    Purchase? purchase;
    try {
      purchase = await ref
          .read(activeTripProvider.notifier)
          .finish(
            removeBoughtFromCart: _removeFromCart,
            addToPantry: transfers.isNotEmpty,
            approvedTransfers: transfers,
          );
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (purchase == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Purchase not acknowledged. Use Retry in the save banner. Your trip is retained.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Shopping trip saved.')));
    context.go('/shop/history');
  }
}

class _ReviewRow extends ConsumerWidget {
  const _ReviewRow({required this.line});

  final TripLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final name = ref.read(productCatalogProvider).byId(line.productId).name;
    final sub = line.substituteName;
    final title = sub == null ? name : '$sub (instead of $name)';

    final parts = <String>['Taking ${line.bought.format()}'];
    if (line.isPartial) parts.add('planned ${line.planned.format()}');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(title),
        subtitle: Text(parts.join(' · ')),
        trailing: Text(line.paid == null ? 'No price' : '${line.paid}'),
      ),
    );
  }
}
