import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'pantry_providers.dart';

class PantryEntryCard extends ConsumerWidget {
  const PantryEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pantryProvider).length;

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: const Icon(Icons.kitchen_outlined, color: TaghraColors.sage),
        title: const Text('Your pantry'),
        subtitle: Text(
          count == 0
              ? 'Nothing recorded. Products not listed are unknown, not zero.'
              : '$count item(s) you have confirmed.',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/shop/pantry'),
      ),
    );
  }
}
