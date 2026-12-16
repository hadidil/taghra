import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/config.dart';
import '../features/account/account_screen.dart';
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
import 'profile_hub.dart';
import 'ux_navigation.dart';

const legacyRouteLocations = {
  '/shop': '/home/browse',
  '/shop/products': '/home/products',
  '/shop/prepare': '/list/review',
  '/shop/cart': '/list',
  '/shop/essentials': '/list/essentials',
  '/shop/pantry': '/home/pantry',
  '/shop/trip': '/list/shop',
  '/shop/trip/review': '/list/shop/review',
  '/shop/history': '/expenses/history',
  '/budget': '/expenses',
  '/shop/profile': '/profile/household',
  '/shop/preferences': '/profile/preferences',
  '/shop/account': '/profile/account',
  '/cook': '/home',
  '/assistant': '/home',
};
String? redirectLegacyLocation(Uri uri) {
  if (AppConfig.acceptsRecoveryCallback(uri)) return '/profile/account';
  final target = legacyRouteLocations[uri.path];
  return target == null ? null : uri.replace(path: target).toString();
}

final appRouter = createAppRouter();

Page<void> _page(BuildContext context, GoRouterState state, Widget child) =>
    CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      reverseTransitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondary, child) =>
          MediaQuery.disableAnimationsOf(context)
          ? child
          : FadeTransition(opacity: animation, child: child),
    );
GoRoute _route(
  String path,
  Widget Function(GoRouterState) screen, {
  List<RouteBase> routes = const [],
}) => GoRoute(
  path: path,
  pageBuilder: (context, state) => _page(context, state, screen(state)),
  routes: routes,
);
Widget _preparation(GoRouterState state) => PrepareGroceriesScreen(
  request: (
    selectionOnly: state.uri.queryParameters['selection'] == '1',
    purchaseId: state.uri.queryParameters['purchase'],
  ),
);
GoRouter createAppRouter({String initialLocation = '/home'}) => GoRouter(
  initialLocation: initialLocation,
  // Normal launches retain platform deep links; explicit account/recovery remounts win.
  overridePlatformDefaultLocation: initialLocation != '/home',
  redirect: (context, state) => redirectLegacyLocation(state.uri),
  routes: [
    _route(
      '/list/shop',
      (_) => const ShoppingScreen(),
      routes: [_route('review', (_) => const TripReviewScreen())],
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => TaghraNavigationShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            _route(
              '/home',
              (_) => const GroceryHomeScreen(),
              routes: [
                _route('setup', (_) => const QuickSetupScreen()),
                _route(
                  'browse',
                  (s) => CategoryGridScreen(
                    planning: s.uri.queryParameters['plan'] == '1',
                  ),
                ),
                _route(
                  'products',
                  (s) => ProductSelectionScreen(
                    planning: s.uri.queryParameters['plan'] == '1',
                  ),
                ),
                _route('prepare', _preparation),
                _route('pantry', (_) => const PantryScreen()),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _route(
              '/list',
              (_) => const CartScreen(),
              routes: [
                _route('review', _preparation),
                _route('essentials', (_) => const EssentialsCheckScreen()),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _route(
              '/expenses',
              (_) => const BudgetScreen(),
              routes: [
                _route('history', (_) => const PurchaseHistoryScreen()),
                _route('plan', (_) => const BudgetScreen()),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            _route(
              '/profile',
              (_) => const ProfileHub(),
              routes: [
                _route('household', (_) => const ProfileScreen()),
                _route('preferences', (_) => const ProductPreferencesScreen()),
                _route('account', (_) => const AccountScreen()),
                _route(
                  'licenses',
                  (_) => const LicensePage(applicationName: 'Taghra'),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);
