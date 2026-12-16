import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/taghra_icons.dart';

const groceryDestinations = [
  ('/list', 'Saved cart', TaghraIcons.list),
  ('/home/products', 'Browse groceries', TaghraIcons.search),
  ('/home/pantry', 'Pantry', TaghraIcons.pantry),
  ('/expenses/history', 'Shopping history', TaghraIcons.history),
  ('/list/shop', 'Active trip', TaghraIcons.shopping),
  ('/profile/household', 'Household profile', TaghraIcons.household),
  ('/profile/preferences', 'Saved preferences', TaghraIcons.preferences),
];

class GroceryShortcuts extends StatelessWidget {
  const GroceryShortcuts({super.key});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Open saved groceries',
    icon: const Icon(TaghraIcons.menu),
    onSelected: (path) => context.push(path),
    itemBuilder: (_) => [
      for (final destination in groceryDestinations)
        PopupMenuItem(value: destination.$1, child: Text(destination.$2)),
    ],
  );
}
