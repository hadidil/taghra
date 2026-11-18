import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

const groceryDestinations = [
  ('/shop/cart', 'Saved cart', Icons.shopping_cart_outlined),
  ('/shop/products', 'Browse groceries', Icons.search),
  ('/shop/pantry', 'Pantry', Icons.kitchen_outlined),
  ('/shop/history', 'Shopping history', Icons.history),
  ('/shop/trip', 'Active trip', Icons.shopping_bag_outlined),
  ('/shop/profile', 'Household profile', Icons.home_outlined),
  ('/shop/preferences', 'Saved preferences', Icons.favorite_outline),
];

class GroceryShortcuts extends StatelessWidget {
  const GroceryShortcuts({super.key});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Open saved groceries',
    icon: const Icon(Icons.menu),
    onSelected: (path) => context.push(path),
    itemBuilder: (_) => [
      for (final destination in groceryDestinations)
        PopupMenuItem(value: destination.$1, child: Text(destination.$2)),
    ],
  );
}
