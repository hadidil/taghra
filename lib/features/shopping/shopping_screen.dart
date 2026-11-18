import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/product_catalog.dart';
import '../../domain/budget_mode.dart';
import '../../domain/category.dart';
import '../../domain/shopping.dart';
import '../profile/restriction_warnings.dart';
import 'shopping_providers.dart';
import 'trip_line_sheet.dart';

class ShoppingScreen extends ConsumerWidget {
  const ShoppingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final trip = ref.watch(activeTripProvider);

    if (trip == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shopping')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No shopping trip in progress.\nStart one from your cart.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shopping'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (_) => _confirmCancel(context, ref),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'cancel', child: Text('Cancel this trip')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                _TripSummary(trip: trip),
                const RestrictionNotice(),
                for (final c in kCategories) ..._section(context, ref, c, trip),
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
                  onPressed: trip.checkedCount == 0
                      ? null
                      : () => context.push('/shop/trip/review'),
                  child: const Text('Review and finish'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    WidgetRef ref,
    Category c,
    ShoppingTrip trip,
  ) {
    final lines = trip.lines
        .where(
          (l) =>
              (l.categoryId ??
                  ref
                      .read(productCatalogProvider)
                      .byId(l.productId)
                      .categoryId) ==
              c.id,
        )
        .toList();
    if (lines.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(c.name, style: Theme.of(context).textTheme.titleMedium),
      ),
      for (final l in lines) _TripRow(line: l),
    ];
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel this trip?'),
        content: const Text(
          'Ticks and prices you entered for this trip will be discarded. '
          'Your cart stays as it is.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep shopping'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard trip'),
          ),
        ],
      ),
    );
    if (discard == true && context.mounted) {
      ref.read(activeTripProvider.notifier).cancel();
      context.pop();
    }
  }
}

class _TripSummary extends StatelessWidget {
  const _TripSummary({required this.trip});

  final ShoppingTrip trip;

  @override
  Widget build(BuildContext context) {
    final total = trip.lines.length;
    final done = trip.checkedCount;
    final textTheme = Theme.of(context).textTheme;
    final spent = trip.spent;
    final missing = trip.checkedWithoutPrice;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$done of $total in your basket',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 12),
            if (!trip.hasAnyPrice)
              const Text(
                'Enter what you pay as you shop to track your budget. '
                'Tap an item to add its price.',
              )
            else if (spent == null)
              const Text('The recorded costs are too large to total.')
            else ...[
              Text('Spent so far (prices you entered): $spent'),
              if (trip.budgetMode == BudgetMode.fixed)
                Text(
                  spent > trip.budget
                      ? 'Over your ${trip.budget} budget by '
                            '${spent - trip.budget}'
                      : 'Left of your ${trip.budget} budget: ${trip.budget - spent}',
                ),
              if (missing > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${missing == 1 ? '1 item in your basket has' : '$missing items in your basket have'} '
                    'no price entered yet, so the real total may be higher.',
                    style: textTheme.bodySmall,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TripRow extends ConsumerWidget {
  const _TripRow({required this.line});

  final TripLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final product = ref.read(productCatalogProvider).byId(line.productId);
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showTripLineSheet(context, line),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Row(
            children: [
              IconButton(
                iconSize: 36,
                tooltip: line.checked
                    ? 'Take ${product.name} out of basket'
                    : 'Put ${product.name} in basket',
                icon: Icon(
                  line.checked
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: TaghraColors.sage,
                ),
                onPressed: () => ref
                    .read(activeTripProvider.notifier)
                    .toggle(line.productId),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(product.name, style: textTheme.titleMedium),
                    Text(_detail(line), style: textTheme.bodySmall),
                    ProductRestrictionWarnings(
                      product: product,
                      substitution: line.substituteName != null,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }

  String _detail(TripLine l) {
    final parts = <String>[
      'Planned ${l.planned.format()}',
      if (l.notes.isNotEmpty) l.notes,
    ];
    if (l.checked) {
      if (l.bought != l.planned) parts.add('Taking ${l.bought.format()}');
      parts.add(l.paid == null ? 'Price not entered' : 'Paid ${l.paid}');
    }
    final sub = l.substituteName;
    if (sub != null) parts.add('Instead: $sub');
    return parts.join(' · ');
  }
}
