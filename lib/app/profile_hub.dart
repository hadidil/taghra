import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'taghra_icons.dart';
import 'ui_components.dart';

/// Stage 1 groups existing entry points; forms and account behavior are retained.
class ProfileHub extends StatelessWidget {
  const ProfileHub({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profile')),
    body: TaghraPage(
      child: ListView(
        children: [
          TaghraCard(
            featured: true,
            child: Text(
              'Household, preferences and account',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: 16),
          for (final destination in const [
            (
              '/profile/household',
              'Household and shopping habits',
              TaghraIcons.household,
            ),
            (
              '/profile/preferences',
              'Product preferences',
              TaghraIcons.preferences,
            ),
            ('/profile/account', 'Account and privacy', TaghraIcons.profile),
            ('/profile/licenses', 'About and licenses', TaghraIcons.info),
          ])
            Card(
              child: ListTile(
                leading: Icon(destination.$3),
                title: Text(destination.$2),
                trailing: const DirectionalChevron(),
                onTap: () => context.push(destination.$1),
              ),
            ),
        ],
      ),
    ),
  );
}

class DirectionalChevron extends StatelessWidget {
  const DirectionalChevron({super.key});
  @override
  Widget build(BuildContext context) => Transform.flip(
    flipX: Directionality.of(context) == TextDirection.rtl,
    child: const Icon(TaghraIcons.forward),
  );
}
