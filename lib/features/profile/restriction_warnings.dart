import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/product_catalog.dart';
import '../../domain/product.dart';
import 'profile_providers.dart';

class RestrictionNotice extends ConsumerWidget {
  const RestrictionNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    if (!profile.hasUnansweredRestrictions &&
        !profile.hasConfirmedRestrictions) {
      return const SizedBox.shrink();
    }
    return Card(
      child: ListTile(
        leading: const Icon(Icons.warning_amber_rounded),
        title: const Text('Allergen information is unverified'),
        subtitle: Text(
          [
            if (profile.hasUnansweredRestrictions)
              'Some restriction answers are unknown.',
            if (profile.hasConfirmedRestrictions)
              'Review your saved restrictions.',
            'Check the exact product label or ask the seller about ingredients and cross-contact.',
          ].join(' '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/shop/profile'),
      ),
    );
  }
}

class ProductRestrictionWarnings extends ConsumerWidget {
  const ProductRestrictionWarnings({
    super.key,
    required this.product,
    this.substitution = false,
  });

  final Product product;
  final bool substitution;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final catalog = ref.watch(productCatalogProvider);
    final warnings = <String>[
      if (substitution &&
          (profile.hasConfirmedRestrictions ||
              profile.hasUnansweredRestrictions))
        'Substitute allergen information is unverified. Check the exact product.',
      for (final entry in profile.activeRestrictions)
        if (!substitution && entry.rule.matches(product))
          if (entry.rule.allergen case final allergen?)
            '${entry.member}: possible ${allergen.label.toLowerCase()} match for a saved ${entry.rule.kind.label.toLowerCase()}. Check the label.'
          else
            '${entry.member}: ${catalog.byId(entry.rule.productId!).name} matches a saved ${entry.rule.kind.label.toLowerCase()}.',
    ];
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Text(
      warnings.join('\n'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    );
  }
}
