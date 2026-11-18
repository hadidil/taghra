import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/restrictions.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/cart/cart_screen.dart';
import 'package:taghra/features/essentials/essentials_check_screen.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/profile/profile_screen.dart';

final now = DateTime.utc(2026, 11, 18, 10);

PantryItem stock(String id, Quantity quantity) => PantryItem(
  productId: id,
  level: StockLevel.have,
  quantity: quantity,
  confirmedAt: now,
  source: PantrySource.manual,
);

Future<ProviderContainer> pumpOffline(
  WidgetTester tester,
  Widget screen,
) async {
  final store = await JournaledStore.open(MemoryStore());
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      planningClockProvider.overrideWithValue(() => now),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: screen),
  );
  return container;
}

Future<void> show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    140,
    scrollable: find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fully stocked cart entry requires explicit removal approval', (
    tester,
  ) async {
    final app = await pumpOffline(
      tester,
      const MaterialApp(home: CartScreen()),
    );
    app.read(cartProvider.notifier).addProducts([productById('chicken')]);
    await app
        .read(pantryProvider.notifier)
        .set(stock('chicken', Quantity.of(2, Unit.kg)));
    await tester.pumpAndSettle();
    final review = find.text('Review removal');
    await show(tester, review);
    expect(app.read(cartProvider), hasLength(1));
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Remove fully stocked item?'), findsOneWidget);
    await tester.tap(find.text('Keep current'));
    await tester.pumpAndSettle();
    expect(app.read(cartProvider), hasLength(1));
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from cart'));
    await tester.pumpAndSettle();
    expect(app.read(cartProvider), isEmpty);
    expect(
      app.read(pantryProvider)['chicken']!.quantity,
      Quantity.of(2, Unit.kg),
    );
  });

  testWidgets(
    'known member match warns while manual quantity controls remain usable',
    (tester) async {
      final app = await pumpOffline(
        tester,
        const MaterialApp(home: CartScreen()),
      );
      await app
          .read(profileProvider.notifier)
          .save(
            const HouseholdProfile(
              restrictions: RestrictionsStatus.unanswered,
              members: [
                HouseholdMember(
                  id: 'child',
                  name: 'Nadia',
                  role: MemberRole.child,
                  restrictions: RestrictionsStatus.hasRestrictions,
                  foodRestrictions: [
                    FoodRestriction.allergen(
                      RestrictionKind.allergy,
                      Allergen.egg,
                    ),
                  ],
                ),
              ],
            ),
          );
      app.read(cartProvider.notifier).addProducts([productById('eggs')]);
      await tester.pumpAndSettle();
      await show(tester, find.text('Allergen information is unverified'));
      expect(
        find.textContaining('Some restriction answers are unknown'),
        findsOneWidget,
      );
      final memberWarning = find.textContaining('Nadia: possible egg match');
      await show(tester, memberWarning);
      expect(memberWarning, findsOneWidget);
      final increase = find.byTooltip('Increase Eggs');
      await tester.ensureVisible(increase);
      await tester.tap(increase);
      await tester.pumpAndSettle();
      expect(
        app.read(cartProvider).single.quantity,
        Quantity.of(13, Unit.each),
      );
    },
  );

  testWidgets(
    'essentials keeps stocked products out of pending review and adds only on tap',
    (tester) async {
      final app = await pumpOffline(
        tester,
        const MaterialApp(home: EssentialsCheckScreen()),
      );
      app.read(cartProvider.notifier).addProducts([productById('pasta')]);
      await app
          .read(pantryProvider.notifier)
          .set(stock('tomato_paste', Quantity.of(140, Unit.g)));
      await tester.pumpAndSettle();
      expect(find.text('Garlic'), findsOneWidget);
      expect(find.text('Already stocked (1)'), findsOneWidget);
      expect(app.read(cartProvider), hasLength(1));
      final add = find.text('Add to cart');
      await show(tester, add);
      expect(add, findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(app.read(cartProvider).map((item) => item.productId), [
        'pasta',
        'garlic',
      ]);
      expect(find.text('Nothing to review right now.'), findsOneWidget);
    },
  );

  testWidgets(
    'household screen saves roster and explicit shopping answers offline',
    (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: TextButton(
                onPressed: () => context.push('/profile'),
                child: const Text('Open profile'),
              ),
            ),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      final app = await pumpOffline(
        tester,
        MaterialApp.router(routerConfig: router),
      );
      await tester.tap(find.text('Open profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add household member'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Nadia');
      await tester.tap(find.text('Not specified'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Child').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save member'));
      await tester.pumpAndSettle();
      expect(find.text('Nadia'), findsOneWidget);
      await tester.tap(find.text('Everyone is listed'));
      await tester.pumpAndSettle();
      await show(tester, find.text('Shopping frequency'));
      final cadence = find.ancestor(
        of: find.text('Shopping frequency'),
        matching: find.byType(DropdownButtonFormField<ShoppingFrequency>),
      );
      await tester.tap(cadence);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Twice a week').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Open profile'), findsOneWidget);
      expect(
        app.read(profileProvider).shoppingFrequency,
        ShoppingFrequency.twiceWeekly,
      );
      expect(app.read(profileProvider).members.single.name, 'Nadia');
      expect(app.read(profileProvider).members.single.role, MemberRole.child);
      expect(app.read(profileProvider).planningHouseholdSize, 1);
      expect(
        app.read(profileProvider).restrictions,
        RestrictionsStatus.unanswered,
      );
    },
  );
}
