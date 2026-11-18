import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/product_catalog.dart';
import '../../domain/cart_item.dart';
import '../../domain/essential.dart';
import '../cart/cart_provider.dart';
import 'essentials_providers.dart';

class EssentialsCheckScreen extends ConsumerWidget {
  const EssentialsCheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final cart = ref.watch(cartProvider);
    final suggestions = ref.watch(essentialSuggestionsProvider);
    final textTheme = Theme.of(context).textTheme;

    List<Widget> group(String title, EssentialDecision? decision) {
      final rows = suggestions.where((s) => s.decision == decision).toList();
      if (rows.isEmpty) return const [];
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(title, style: textTheme.titleMedium),
        ),
        for (final s in rows) _SuggestionCard(suggestion: s),
      ];
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Smart Essentials Check')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text(
            'These are optional reminders, not required ingredients. '
            'Nothing is added unless you tap Add to cart. Your answers '
            'here apply to this check only and are not saved as '
            'long-term preferences.',
          ),
          if (cart.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text('Your cart is empty. Add products first.'),
            )
          else if (suggestions.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text('No suggestions for your current cart.'),
            )
          else ...[
            ...group('Suggested for your cart', null),
            ...group('You already have it', EssentialDecision.haveIt),
            ...group('Not needed', EssentialDecision.notNeeded),
            ...group('Remind me later', EssentialDecision.remindLater),
          ],
        ],
      ),
    );
  }
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({required this.suggestion});

  final EssentialSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(productCatalogProvider);
    final product = ref.read(productCatalogProvider).byId(suggestion.productId);
    final names = suggestion.triggeredBy
        .map((id) => ref.read(productCatalogProvider).byId(id).name)
        .join(', ');
    final decision = suggestion.decision;
    final decisions = ref.read(essentialDecisionsProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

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
              '${suggestion.kind.label}. Often used with: $names. '
              'Suggested only, not added.',
              style: textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (decision == null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () => _add(context, ref),
                    child: const Text('Add to cart'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        decisions.set(product.id, EssentialDecision.haveIt),
                    child: const Text('Have it'),
                  ),
                  OutlinedButton(
                    onPressed: () =>
                        decisions.set(product.id, EssentialDecision.notNeeded),
                    child: const Text('Not needed'),
                  ),
                  OutlinedButton(
                    onPressed: () => decisions.set(
                      product.id,
                      EssentialDecision.remindLater,
                    ),
                    child: const Text('Remind later'),
                  ),
                ],
              )
            else
              TextButton(
                onPressed: () => decisions.reset(product.id),
                child: const Text('Change my answer'),
              ),
          ],
        ),
      ),
    );
  }

  void _add(BuildContext context, WidgetRef ref) {
    final product = ref.read(productCatalogProvider).byId(suggestion.productId);
    ref.read(cartProvider.notifier).addProducts([
      product,
    ], source: ItemSource.essentialsCheck);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text('${product.name} added to your cart.')),
      );
  }
}
