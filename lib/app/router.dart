import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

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
                builder: (context, state) => Scaffold(
                  appBar: AppBar(title: Text(t.$2)),
                  body: Center(child: Text(t.$2)),
                ),
              ),
            ],
          ),
      ],
    ),
  ],
);
