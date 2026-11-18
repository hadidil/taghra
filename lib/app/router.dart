import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/budget/budget_screen.dart';
import '../features/cart/cart_screen.dart';
import '../features/essentials/essentials_check_screen.dart';
import '../features/pantry/pantry_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/profile/quick_setup_screen.dart';
import '../features/shop/category_grid_screen.dart';
import '../features/shop/grocery_home_screen.dart';
import '../features/shop/prepare_groceries_screen.dart';
import '../features/shop/product_preferences_screen.dart';
import '../features/shop/product_selection_screen.dart';
import '../features/shopping/purchase_history_screen.dart';
import '../features/shopping/shopping_screen.dart';
import '../features/shopping/trip_review_screen.dart';

const _tabs = [
  ('home', 'Home', Icons.home_outlined),
  ('shop', 'Shop', Icons.shopping_basket_outlined),
  ('cook', 'Cook', Icons.restaurant_outlined),
  ('budget', 'Budget', Icons.account_balance_wallet_outlined),
  ('assistant', 'Assistant', Icons.chat_bubble_outline),
];

final appRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: shell.goBranch,
          destinations: [
            for (final t in _tabs)
              NavigationDestination(icon: Icon(t.$3), label: t.$2),
          ],
        ),
      ),
      branches: [
        for (final t in _tabs)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/${t.$1}',
                builder: (context, state) => t.$1 == 'shop'
                    ? CategoryGridScreen(
                        planning: state.uri.queryParameters['plan'] == '1',
                      )
                    : t.$1 == 'home'
                    ? const GroceryHomeScreen()
                    : t.$1 == 'budget'
                    ? const BudgetScreen()
                    : Scaffold(
                        appBar: AppBar(title: Text(t.$2)),
                        body: Center(child: Text(t.$2)),
                      ),
                routes: [
                  if (t.$1 == 'home')
                    GoRoute(
                      path: 'setup',
                      builder: (context, state) => const QuickSetupScreen(),
                    ),
                  if (t.$1 == 'shop') ...[
                    GoRoute(
                      path: 'preferences',
                      builder: (context, state) =>
                          const ProductPreferencesScreen(),
                    ),
                    GoRoute(
                      path: 'products',
                      builder: (context, state) => ProductSelectionScreen(
                        planning: state.uri.queryParameters['plan'] == '1',
                      ),
                    ),
                    GoRoute(
                      path: 'prepare',
                      builder: (context, state) => PrepareGroceriesScreen(
                        request: (
                          selectionOnly:
                              state.uri.queryParameters['selection'] == '1',
                          purchaseId: state.uri.queryParameters['purchase'],
                        ),
                      ),
                    ),
                    GoRoute(
                      path: 'cart',
                      builder: (context, state) => const CartScreen(),
                    ),
                    GoRoute(
                      path: 'essentials',
                      builder: (context, state) =>
                          const EssentialsCheckScreen(),
                    ),
                    GoRoute(
                      path: 'profile',
                      builder: (context, state) => const ProfileScreen(),
                    ),
                    GoRoute(
                      path: 'pantry',
                      builder: (context, state) => const PantryScreen(),
                    ),
                    GoRoute(
                      path: 'trip',
                      builder: (context, state) => const ShoppingScreen(),
                      routes: [
                        GoRoute(
                          path: 'review',
                          builder: (context, state) => const TripReviewScreen(),
                        ),
                      ],
                    ),
                    GoRoute(
                      path: 'history',
                      builder: (context, state) =>
                          const PurchaseHistoryScreen(),
                    ),
                  ],
                ],
              ),
            ],
          ),
      ],
    ),
  ],
);
