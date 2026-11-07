import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../domain/profile.dart';
import 'profile_providers.dart';

class ProfileNoticeCard extends ConsumerWidget {
  const ProfileNoticeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(profileProvider).restrictions;
    if (status != RestrictionsStatus.unanswered) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: const Icon(
          Icons.health_and_safety_outlined,
          color: TaghraColors.sage,
        ),
        title: const Text('Allergies and restrictions not answered'),
        subtitle: const Text(
          'Answer them before you treat this cart as final. Taghra does not '
          'filter products by allergy yet and cannot guarantee safety.',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/shop/profile'),
      ),
    );
  }
}
