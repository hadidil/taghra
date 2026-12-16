import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'taghra_icons.dart';
import 'theme.dart';

/// These navigation labels are localized now; screen-copy migration follows later.
List<String> navigationLabels(BuildContext context) =>
    switch (Localizations.localeOf(context).languageCode) {
      'fr' => const ['Accueil', 'Ma liste', 'Dépenses', 'Profil'],
      'ar' => const ['الرئيسية', 'قائمتي', 'المصاريف', 'حسابي'],
      _ => const ['Home', 'My List', 'Expenses', 'Profile'],
    };
const navigationIcons = [
  TaghraIcons.home,
  TaghraIcons.list,
  TaghraIcons.expenses,
  TaghraIcons.profile,
];

class TaghraNavigationShell extends StatelessWidget {
  const TaghraNavigationShell({super.key, required this.shell});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context) {
    final labels = navigationLabels(context);
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 21;
    return Scaffold(
      body: Row(
        children: [
          if (wide)
            SafeArea(
              child: NavigationRail(
                selectedIndex: shell.currentIndex,
                onDestinationSelected: shell.goBranch,
                labelType: NavigationRailLabelType.all,
                minWidth: largeText ? 144 : 100,
                destinations: [
                  for (var i = 0; i < labels.length; i++)
                    NavigationRailDestination(
                      icon: Icon(navigationIcons[i]),
                      label: Text(labels[i]),
                    ),
                ],
              ),
            ),
          Expanded(child: shell),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : TaghraNavigationBar(
              selectedIndex: shell.currentIndex,
              labels: labels,
              onSelected: shell.goBranch,
            ),
    );
  }
}

/// Intrinsic height lets translated navigation labels grow at large text sizes.
class TaghraNavigationBar extends StatelessWidget {
  const TaghraNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.labels,
    required this.onSelected,
  });
  final int selectedIndex;
  final List<String> labels;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.surface,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 4,
          vertical: 8,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: selectedIndex == i,
                  button: true,
                  label: labels[i],
                  child: ExcludeSemantics(
                    child: Tooltip(
                      message: labels[i],
                      child: InkWell(
                        key: ValueKey('nav-$i'),
                        onTap: () => onSelected(i),
                        borderRadius: BorderRadius.circular(16),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 64,
                          ),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: selectedIndex == i
                                        ? context.palette.sage
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 4,
                                    ),
                                    child: Icon(
                                      navigationIcons[i],
                                      size: 24,
                                      color: selectedIndex == i
                                          ? context.palette.onSage
                                          : context.palette.textMuted,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  labels[i],
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: selectedIndex == i
                                            ? context.palette.onSage
                                            : context.palette.textMuted,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
