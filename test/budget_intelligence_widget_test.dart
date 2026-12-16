import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/router.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/budget_mode.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/budget/budget_screen.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/cart/cart_screen.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/shop/grocery_home_screen.dart';
import 'package:taghra/main.dart';

final now = DateTime.utc(2026, 11, 18, 12);

Future<ProviderContainer> pump(WidgetTester tester, Widget child) async {
  final store = await JournaledStore.open(MemoryStore());
  final container = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(store),
      planningClockProvider.overrideWithValue(() => now),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: child),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    120,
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

Future<void> chickenPrice(ProviderContainer app) async {
  await app
      .read(priceObservationsProvider.notifier)
      .add(
        PriceObservation(
          productId: 'chicken',
          price: PackPrice(
            price: Money.parse('40'),
            packSize: Quantity.of(1, Unit.kg),
          ),
          store: 'Test market',
          city: 'Rabat',
          observedAt: now,
          source: PriceSource.user,
          verification: VerificationStatus.userConfirmed,
        ),
      );
}

void main() {
  testWidgets(
    'Home opens Budget and saved cart, and the Budget tab reports the same state',
    (tester) async {
      appRouter.go('/home');
      final app = await pump(tester, const TaghraApp());
      app.read(cartProvider.notifier).addProducts([productById('chicken')]);
      await app.read(priceCityProvider.notifier).set('Rabat');
      await chickenPrice(app);
      await tester.pumpAndSettle();

      expect(find.byType(GroceryHomeScreen), findsOneWidget);
      await reveal(tester, find.text('Grocery budget'));
      await tester.tap(find.text('Grocery budget'));
      await tester.pumpAndSettle();
      expect(find.byType(BudgetScreen), findsOneWidget);
      expect(
        find.textContaining('Current cart plan: 36.00 MAD'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open cart'));
      await tester.pumpAndSettle();
      expect(find.byType(CartScreen), findsOneWidget);
      appRouter.go('/home');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(find.byType(BudgetScreen), findsOneWidget);
      expect(
        find.textContaining('Current cart plan: 36.00 MAD'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Budget settings can select estimate mode and save an offline city',
    (tester) async {
      final app = await pump(tester, const MaterialApp(home: BudgetScreen()));
      await tester.tap(find.text('Fixed MAD budget'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<BudgetMode>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Estimate required budget').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Salé');
      await tester.tap(find.text('Save budget settings'));
      await tester.pumpAndSettle();
      expect(app.read(profileProvider).budgetMode, BudgetMode.estimate);
      expect(app.read(priceCityProvider), 'Salé');
      expect(find.text('Estimate required budget'), findsOneWidget);
    },
  );

  testWidgets(
    'Budget previews an optional change and only applies it after confirmation',
    (tester) async {
      final app = await pump(tester, const MaterialApp(home: BudgetScreen()));
      app.read(cartProvider.notifier)
        ..addProducts([productById('chicken')])
        ..setPriority('chicken', ItemPriority.optional);
      await app
          .read(profileProvider.notifier)
          .saveWithCity(
            const HouseholdProfile(budgetMode: BudgetMode.minimize),
            'Rabat',
          );
      await chickenPrice(app);
      await tester.pumpAndSettle();

      final proposal = find.text('Reduce optional quantity');
      await reveal(tester, proposal);
      await tester.tap(proposal);
      await tester.pumpAndSettle();
      expect(find.textContaining('Before · Chicken, 900 g'), findsOneWidget);
      expect(find.textContaining('After · Chicken, 675 g'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(app.read(cartProvider).single.quantity, Quantity.of(900, Unit.g));
      await tester.tap(proposal);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve change'));
      await tester.pumpAndSettle();
      expect(app.read(cartProvider).single.quantity, Quantity.of(675, Unit.g));
      expect(app.read(cartProvider).single.quantityEdited, isTrue);
    },
  );

  testWidgets(
    'price entry is reachable for a catalog product outside the cart',
    (tester) async {
      final app = await pump(tester, const MaterialApp(home: BudgetScreen()));
      await tester.tap(find.text('Record a price'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'chicken');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chicken'));
      await tester.pumpAndSettle();
      expect(find.text('Price for Chicken'), findsOneWidget);

      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      );
      await tester.enterText(field('Price (MAD)'), '30.50');
      await tester.enterText(field('Store or souk (optional)'), 'Market test');
      await reveal(tester, field('City'));
      await tester.enterText(field('City'), 'Rabat');
      await reveal(tester, find.text('Save price'));
      await tester.tap(find.text('Save price'));
      await tester.pumpAndSettle();
      expect(app.read(cartProvider), isEmpty);
      final saved = app.read(priceObservationsProvider).single;
      expect(saved.source, PriceSource.user);
      expect(saved.city, 'Rabat');
      expect(saved.observedAt, now);
      expect(saved.price.price, Money.parse('30.50'));
      expect(app.read(priceCityProvider), 'Rabat');
    },
  );
}
