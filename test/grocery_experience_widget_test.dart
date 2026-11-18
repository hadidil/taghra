import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/app/router.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/core/planning_clock.dart';
import 'package:taghra/data/journaled_store.dart';
import 'package:taghra/data/local_store.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/budget.dart';
import 'package:taghra/domain/pantry.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/price_observation.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/budget/budget_providers.dart';
import 'package:taghra/features/budget/price_entry_sheet.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/cart/cart_screen.dart';
import 'package:taghra/features/pantry/pantry_providers.dart';
import 'package:taghra/features/profile/profile_providers.dart';
import 'package:taghra/features/profile/quick_setup_screen.dart';
import 'package:taghra/features/shop/category_grid_screen.dart';
import 'package:taghra/features/shop/current_selection.dart';
import 'package:taghra/features/shop/prepare_groceries_screen.dart';
import 'package:taghra/features/shopping/shopping_providers.dart';
import 'package:taghra/main.dart';

final now = DateTime.utc(2026, 11, 18, 15);

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  MemoryStore? raw,
  Widget child = const TaghraApp(),
}) async {
  appRouter.go('/home');
  final data = await JournaledStore.open(raw ?? MemoryStore());
  final app = ProviderContainer(
    overrides: [
      localStoreProvider.overrideWithValue(data),
      planningClockProvider.overrideWithValue(() => now),
    ],
  );
  addTearDown(app.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: app, child: child),
  );
  await tester.pumpAndSettle();
  return app;
}

Future<void> click(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'offline grocery screens complete a trip and recover a reviewable repeat shop',
    (tester) async {
      final raw = MemoryStore();
      final app = await pumpApp(tester, raw: raw);
      await click(tester, find.text('Start shopping manually'));
      app.read(cartProvider.notifier).addProducts([
        productById('chicken'),
        productById('eggs'),
      ]);
      await app
          .read(pantryProvider.notifier)
          .set(
            PantryItem(
              productId: 'chicken',
              level: StockLevel.have,
              quantity: Quantity.of(200, Unit.g),
              confirmedAt: now,
              source: PantrySource.manual,
            ),
          );
      await tester.pumpAndSettle();
      await click(tester, find.text('Smart Essentials Check'));
      expect(find.text('Garlic'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.byType(CartScreen),
        findsOneWidget,
        reason: 'Back from essentials should recover the saved cart',
      );
      final budgetCheck = find.text('Budget check pending');
      await tester.scrollUntilVisible(budgetCheck, -110);
      await click(tester, budgetCheck);
      expect(find.text('Grocery budget'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await click(tester, find.text('Start shopping'));
      await click(tester, find.byTooltip('Put Chicken in basket'));
      await click(tester, find.text('Chicken'));
      final paid = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Total paid (MAD, optional)',
      );
      await tester.enterText(paid, '32.50');
      await click(tester, find.text('Save'));
      await click(tester, find.text('Review and finish'));
      final transfer = find.text('Add what I bought to my pantry');
      await tester.scrollUntilVisible(transfer, 135);
      await click(tester, transfer);
      final detail = find.textContaining('200 g in pantry + 900 g bought');
      await tester.scrollUntilVisible(detail, 120);
      expect(detail, findsOneWidget);
      await click(tester, find.text('Confirm and save purchase record'));
      expect(
        app.read(purchaseHistoryProvider).single.spent,
        Money.parse('32.50'),
      );
      expect(
        app.read(pantryProvider)['chicken']!.quantity,
        Quantity.of(1.1, Unit.kg),
      );
      expect(app.read(activeTripProvider), isNull);

      await tester.pumpWidget(const SizedBox());
      final restarted = await pumpApp(tester, raw: raw);
      final history = find.text('Shopping history');
      await tester.scrollUntilVisible(history, 130);
      await click(tester, history);
      final record = find.textContaining('32.50 MAD');
      await click(tester, record);
      await click(tester, find.text('Review a repeat shop'));
      expect(find.byType(PrepareGroceriesScreen), findsOneWidget);
      expect(find.text('Bought on this confirmed trip.'), findsOneWidget);
      expect(
        find.textContaining('After 1.1 kg confirmed stock'),
        findsOneWidget,
      );
      expect(restarted.read(cartProvider).single.productId, 'eggs');
    },
  );

  testWidgets(
    'first manual choice skips the questionnaire and persists on restart',
    (tester) async {
      final raw = MemoryStore();
      final semantics = tester.ensureSemantics();
      final app = await pumpApp(tester, raw: raw);
      expect(find.bySemanticsLabel('Start shopping manually'), findsOneWidget);
      semantics.dispose();
      await click(tester, find.text('Start shopping manually'));
      expect(find.byType(CartScreen), findsOneWidget);
      expect(find.byType(QuickSetupScreen), findsNothing);
      expect(app.read(profileProvider).grocerySetup, GrocerySetup.manual);

      await tester.pumpWidget(const SizedBox());
      final restarted = await pumpApp(tester, raw: raw);
      expect(find.text('Start shopping manually'), findsNothing);
      expect(find.text('Prepare my groceries'), findsOneWidget);
      expect(
        restarted.read(profileProvider).restrictions,
        RestrictionsStatus.unanswered,
      );
      expect(restarted.read(profileProvider).completedSetup, isFalse);
    },
  );

  testWidgets(
    'new smart shopper selects groceries, reviews missing evidence, and explicitly adds edited amounts',
    (tester) async {
      final app = await pumpApp(tester);
      await click(tester, find.text('Prepare a smart grocery cart'));
      await click(tester, find.byType(DropdownButtonFormField<int>));
      await click(tester, find.text('2 people').last);
      await click(
        tester,
        find.byType(DropdownButtonFormField<ShoppingCadence>),
      );
      await click(tester, find.text('Weekly shop').last);
      await click(tester, find.text('Save and choose categories'));
      expect(find.byType(CategoryGridScreen), findsOneWidget);
      expect(app.read(profileProvider).householdSize, 2);
      expect(app.read(profileProvider).cadence, ShoppingCadence.weekly);

      await click(tester, find.text('Proteins'));
      await click(tester, find.text('Continue'));
      await tester.enterText(
        find.byKey(const Key('product-search')),
        'chicken',
      );
      await tester.pumpAndSettle();
      await click(tester, find.text('Chicken'));
      await click(tester, find.text('Review 1 selected'));
      expect(find.byType(PrepareGroceriesScreen), findsOneWidget);
      expect(app.read(cartProvider), isEmpty);
      expect(find.text('Allergen information is unverified'), findsOneWidget);
      expect(
        find.text('No price recorded for this exact product.'),
        findsOneWidget,
      );
      await click(tester, find.text('Set amount for Chicken'));
      final input = find.byKey(const Key('quick-quantity-amount'));
      await tester.enterText(input, 'wrong');
      await click(tester, find.text('Use quantity'));
      expect(find.text('Enter a positive quantity'), findsOneWidget);
      expect(app.read(cartProvider), isEmpty);
      await tester.enterText(input, '0.825');
      await click(tester, find.text('Use quantity'));
      await click(tester, find.text('Approve and add 1'));
      expect(app.read(cartProvider).single.quantity, Quantity.of(825, Unit.g));
      expect(app.read(cartProvider).single.quantityEdited, isTrue);
      expect(app.read(currentSelectionProvider), isEmpty);
      expect(find.byType(CartScreen), findsOneWidget);
      expect(find.text('Budget check pending'), findsOneWidget);

      final quick = find.byTooltip('Edit quantity for Chicken');
      await tester.scrollUntilVisible(quick, 160);
      await click(tester, quick);
      await tester.enterText(input, '0.75');
      await click(tester, find.text('Save quantity'));
      expect(app.read(cartProvider).single.quantity, Quantity.of(750, Unit.g));
    },
  );

  testWidgets(
    'quick setup is operable at 200 percent text scale and announces input errors',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpApp(
        tester,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const QuickSetupScreen(),
        ),
      );
      expect(find.text('Save and choose categories'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final optional = find.text('Budget and city (optional)');
      await tester.scrollUntilVisible(optional, 130);
      await click(tester, optional);
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Fixed shopping limit (MAD)',
      );
      await tester.scrollUntilVisible(
        field,
        120,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.enterText(field, '0');
      await click(tester, find.text('Save and choose categories'));
      expect(
        find.text('Enter a positive budget or leave it blank.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a historical quote can reuse shop details without filling the price or refreshing its date',
    (tester) async {
      final product = productById('chicken');
      final app = await pumpApp(
        tester,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showPriceEntrySheet(context, product),
                  child: const Text('Open quote'),
                ),
              ),
            ),
          ),
        ),
      );
      final observed = now.subtract(const Duration(days: 30));
      await app
          .read(priceObservationsProvider.notifier)
          .add(
            PriceObservation(
              productId: product.id,
              price: PackPrice(
                price: Money.parse('32'),
                packSize: Quantity.of(400, Unit.g),
              ),
              store: 'Test souk',
              city: 'Rabat',
              observedAt: observed,
              source: PriceSource.user,
              verification: VerificationStatus.userConfirmed,
              observedUnit: Unit.g,
              shoppingSource: ShoppingSource.souk,
            ),
            useCityForBudget: true,
          );
      app.read(cartProvider.notifier).addProducts([product]);
      await click(tester, find.text('Open quote'));
      expect(find.textContaining('Saved quote on'), findsOneWidget);
      await click(tester, find.text('Reuse shop and unit details'));
      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
      );
      expect(
        tester.widget<TextField>(field('Price (MAD)')).controller!.text,
        '',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('price-quantity')))
            .controller!
            .text,
        '400',
      );
      expect(
        tester
            .widget<TextField>(field('Store or souk (optional)'))
            .controller!
            .text,
        'Test souk',
      );
      expect(app.read(priceObservationsProvider).single.observedAt, observed);
      expect(
        app.read(budgetSummaryProvider).lines.single.grade,
        PriceGrade.stale,
      );
    },
  );
}
