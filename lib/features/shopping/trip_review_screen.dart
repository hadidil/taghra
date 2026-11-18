import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/product_catalog.dart';
import '../../data/purchase_completion.dart';
import '../cart/cart_provider.dart';
import '../../domain/shopping.dart';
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
    final pantryEligible = bought.where((l) => l.substituteName == null).length;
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

    return Scaffold(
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
                    '$pantryEligible item(s) would be recorded as in stock '
                    'with the quantity you took. Substituted items are not '
                    'added. Left off, your pantry is not changed.',
                  ),
                  value: _addToPantry,
                  onChanged: (v) => setState(() => _addToPantry = v),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: bought.isEmpty || _saving ? null : _confirm,
                  child: Text(
                    _saving
                        ? 'Saving purchase?'
                        : 'Confirm and save purchase record',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    setState(() => _saving = true);
    final purchase = await ref
        .read(activeTripProvider.notifier)
        .finish(
          removeBoughtFromCart: _removeFromCart,
          addToPantry: _addToPantry,
        );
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
