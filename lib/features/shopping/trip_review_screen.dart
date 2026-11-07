import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/seed_products.dart';
import '../../domain/shopping.dart';
import 'shopping_providers.dart';

class TripReviewScreen extends ConsumerStatefulWidget {
  const TripReviewScreen({super.key});

  @override
  ConsumerState<TripReviewScreen> createState() => _TripReviewScreenState();
}

class _TripReviewScreenState extends ConsumerState<TripReviewScreen> {
  bool _removeFromCart = true;

  // Off by default. Nothing is assumed to be in stock unless chosen.
  bool _addToPantry = false;

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review your trip')),
        body: const Center(child: Text('No shopping trip in progress.')),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final bought = trip.lines.where((l) => l.checked).toList();
    final notBought = trip.lines.where((l) => !l.checked).toList();
    final fullyBought = bought.where((l) => l.isFullyBought).length;
    final pantryEligible = bought.where((l) => l.substituteName == null).length;
    final missing = trip.checkedWithoutPrice;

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
                      '${notBought.map((l) => productById(l.productId).name).join(', ')}. '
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
                          'Total of the prices you entered: ${trip.spent}',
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remove fully bought items from my cart'),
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
                  onPressed: bought.isEmpty ? null : _confirm,
                  child: const Text('Confirm and save purchase record'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirm() {
    final purchase = ref
        .read(activeTripProvider.notifier)
        .finish(
          removeBoughtFromCart: _removeFromCart,
          addToPantry: _addToPantry,
        );
    if (purchase == null) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Shopping trip saved.')));
    context.go('/shop/history');
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.line});

  final TripLine line;

  @override
  Widget build(BuildContext context) {
    final name = productById(line.productId).name;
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
