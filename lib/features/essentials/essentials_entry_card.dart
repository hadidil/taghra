import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'essentials_providers.dart';

class EssentialsEntryCard extends ConsumerWidget {
  const EssentialsEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref
        .watch(essentialSuggestionsProvider)
        .where((s) => s.decision == null)
        .length;

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: const Icon(Icons.checklist_outlined, color: TaghraColors.sage),
        title: const Text('Smart Essentials Check'),
        subtitle: Text(
          pending == 0
              ? 'Nothing to review right now.'
              : '$pending possible forgotten items to review',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/shop/essentials'),
      ),
    );
  }
}
