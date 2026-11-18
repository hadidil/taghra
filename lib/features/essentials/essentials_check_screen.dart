import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/planning_refresh.dart';
import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../domain/essential.dart';
import '../../domain/pantry.dart';
import '../cart/cart_provider.dart';
import '../pantry/pantry_item_sheet.dart';
import '../profile/restriction_warnings.dart';
import 'essentials_providers.dart';

class EssentialsCheckScreen extends ConsumerWidget {
  const EssentialsCheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final suggestions = ref.watch(essentialSuggestionsProvider);
    final pending = suggestions.where((entry) => entry.pending).toList()
      ..sort((a, b) => b.purchaseCount.compareTo(a.purchaseCount));

    bool needsStock(EssentialSuggestion entry) =>
        entry.stock == PantryUse.lowStock ||
        entry.stock == PantryUse.outOfStock;

    return PlanningRefresh(
      child: Scaffold(
        appBar: AppBar(title: const Text('Smart Essentials Check')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text(
              'Review possible essentials for this cart. Tap Add to cart to include an item. '
              'Remind later brings it back to this check after a day when it is still relevant.',
            ),
            const RestrictionNotice(),
            if (cart.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: Text('Add groceries to your cart to start a check.'),
              )
            else if (pending.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Nothing to review right now.'),
              ),
            ..._group(context, 'Restock candidates', pending.where(needsStock)),
            ..._group(
              context,
              'Check your stock',
              pending.where(
                (entry) =>
                    !needsStock(entry) && entry.stock != PantryUse.usable,
              ),
            ),
            ..._group(
              context,
              'Optional top-ups',
              pending.where((entry) => entry.stock == PantryUse.usable),
            ),
            ..._group(
              context,
              'Already stocked',
              suggestions.where(
                (entry) =>
                    entry.stocked || entry.decision == EssentialDecision.haveIt,
              ),
              collapsed: true,
            ),
            ..._group(
              context,
              'Not needed this check',
              suggestions.where(
                (entry) =>
                    !entry.stocked &&
                    entry.decision == EssentialDecision.notNeeded,
              ),
              collapsed: true,
            ),
            ..._group(
              context,
              'Review later',
              suggestions.where(
                (entry) =>
                    !entry.stocked &&
                    entry.decision == EssentialDecision.remindLater,
              ),
              collapsed: true,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _group(
    BuildContext context,
    String title,
    Iterable<EssentialSuggestion> entries, {
    bool collapsed = false,
  }) {
    if (entries.isEmpty) return const [];
    final rows = [
      for (final entry in entries) _SuggestionCard(suggestion: entry),
    ];
    if (collapsed) {
      return [
        ExpansionTile(title: Text('$title (${rows.length})'), children: rows),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      ...rows,
    ];
  }
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({required this.suggestion});

  final EssentialSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(productCatalogProvider);
    final product = catalog.byId(suggestion.productId);
    final names = suggestion.triggeredBy
        .map((id) => catalog.byId(id).name)
        .join(', ');
    final decisions = ref.read(essentialDecisionsProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final defer = suggestion.deferredUntil?.toLocal();
    final dates = MaterialLocalizations.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              [
                if (names.isNotEmpty) 'Related to $names.',
                if (suggestion.habit case final habit?)
                  'Your preference: $habit.',
                if (suggestion.purchaseCount > 0)
                  'Bought on ${suggestion.purchaseCount} confirmed trips in the last 90 days.',
                _stockText(),
                if (defer != null)
                  'Returns to this check after ${dates.formatShortDate(defer)} at ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(defer))} if still relevant.',
              ].join(' '),
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (suggestion.pending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () => _save(
                      context,
                      () => decisions.add(product.id),
                      success: '${product.name} added to your cart.',
                    ),
                    child: const Text('Add to cart'),
                  ),
                  OutlinedButton(
                    onPressed: () => _save(
                      context,
                      () => decisions.set(product.id, EssentialDecision.haveIt),
                    ),
                    child: const Text('Have it'),
                  ),
                  OutlinedButton(
                    onPressed: () => _save(
                      context,
                      () => decisions.set(
                        product.id,
                        EssentialDecision.notNeeded,
                      ),
                    ),
                    child: const Text('Not needed'),
                  ),
                  OutlinedButton(
                    onPressed: () => _save(
                      context,
                      () => decisions.set(
                        product.id,
                        EssentialDecision.remindLater,
                      ),
                      success: 'Deferred in the essentials check for one day.',
                    ),
                    child: const Text('Remind later'),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  if (!suggestion.stocked && suggestion.decision != null)
                    TextButton(
                      onPressed: () =>
                          _save(context, () => decisions.reset(product.id)),
                      child: const Text('Change my answer'),
                    ),
                  if (suggestion.stocked ||
                      suggestion.decision == EssentialDecision.haveIt)
                    TextButton(
                      onPressed: () => showPantryItemSheet(context, product),
                      child: Text(
                        suggestion.stocked
                            ? 'Review pantry stock'
                            : 'Record pantry stock',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _stockText() {
    if (suggestion.stocked) {
      return 'You have recently confirmed stock in the pantry.';
    }
    if (suggestion.decision == EssentialDecision.haveIt) {
      return 'You said you have it. Record your pantry amount to use it in quantity estimates.';
    }
    return switch (suggestion.stock) {
      PantryUse.usable =>
        'The recorded stock is below the high end of the provisional estimate.',
      PantryUse.amountUnknown => 'Pantry amount is unknown.',
      PantryUse.unrecorded => 'Pantry stock is unknown.',
      PantryUse.lowStock => 'You marked pantry stock as low.',
      PantryUse.outOfStock => 'You marked this as out of stock.',
      PantryUse.stale => 'Confirm your pantry stock again to use it.',
      PantryUse.expired => 'The recorded best-before date has passed.',
      PantryUse.incompatible => 'The recorded stock uses an incompatible unit.',
    };
  }

  Future<void> _save(
    BuildContext context,
    Future<bool> Function() action, {
    String? success,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      message = await action() ? success : 'Use Retry in the save banner.';
    } on FormatException catch (error) {
      message = error.message;
    } on StorageFailure catch (error) {
      message = error.toString();
    }
    if (messenger.mounted && message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
