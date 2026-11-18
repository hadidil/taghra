import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/essentials_catalog.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/essential.dart';
import 'package:taghra/domain/essential_review.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';
import 'package:taghra/features/essentials/essentials_providers.dart';

const scenario = {
  'chicken',
  'eggs',
  'potatoes',
  'tomatoes',
  'onions',
  'bread',
  'pasta',
  'bananas',
};

void main() {
  final now = DateTime.utc(2026, 11, 18);
  List<EssentialSuggestion> suggest(
    Set<String> cart, [
    Map<String, EssentialReview> reviews = const {},
  ]) => suggestEssentials(
    cart: [
      for (final id in cart)
        CartItem(
          productId: id,
          quantity: Quantity.of(1, productById(id).defaultUnit),
        ),
    ],
    products: {for (final product in kSeedProducts) product.id: product},
    pantry: const {},
    preferences: const {},
    profile: const HouseholdProfile(),
    purchases: const [],
    reviews: reviews,
    estimate: (_) => null,
    now: now,
    rules: kEssentialRules,
  );

  test('catalog only references real products', () {
    final ids = kSeedProducts.map((p) => p.id).toSet();
    for (final rule in kEssentialRules) {
      expect(ids, contains(rule.productId));
      for (final trigger in rule.triggers) {
        expect(ids, contains(trigger), reason: '${rule.productId} <- $trigger');
      }
    }
  });

  group('suggestEssentials', () {
    test('acceptance scenario suggests garlic and tomato paste', () {
      final result = suggest(scenario);
      final ids = result.map((s) => s.productId).toList();

      expect(ids, containsAll(['garlic', 'tomato_paste']));
      expect(ids, isNot(contains('sugar'))); // no tea in the cart
      expect(result.every((s) => s.decision == null), isTrue);

      final garlic = result.firstWhere((s) => s.productId == 'garlic');
      expect(garlic.triggeredBy, contains('pasta'));
    });

    test('never suggests what is already in the cart', () {
      final result = suggest({...scenario, 'garlic'});
      expect(result.map((s) => s.productId), isNot(contains('garlic')));
    });

    test('no trigger products means no suggestions', () {
      expect(suggest({'bananas'}), isEmpty);
      expect(suggest({}), isEmpty);
    });

    test('answers are attached to suggestions without hiding them', () {
      final result = suggest(
        {'pasta'},
        {
          'garlic': EssentialReview(
            decision: EssentialDecision.notNeeded,
            answeredAt: now,
            expiresAt: now.add(const Duration(days: 1)),
            contextKey: '["pasta"]',
          ),
        },
      );
      final garlic = result.firstWhere((s) => s.productId == 'garlic');
      expect(garlic.decision, EssentialDecision.notNeeded);
    });
  });

  group('with the cart', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
    });

    test('suggestions never change the cart by themselves', () {
      container
          .read(cartProvider.notifier)
          .addProducts(scenario.map(productById));

      final suggestions = container.read(essentialSuggestionsProvider);
      expect(suggestions, isNotEmpty);
      expect(container.read(cartProvider).length, 8);
    });

    test('adding garlic and tomato paste gives the 10-item scenario', () {
      final cart = container.read(cartProvider.notifier);
      cart.addProducts(scenario.map(productById));

      cart.addProducts([
        productById('garlic'),
        productById('tomato_paste'),
      ], source: ItemSource.essentialsCheck);

      final items = container.read(cartProvider);
      expect(items.length, 10);

      final garlic = items.firstWhere((i) => i.productId == 'garlic');
      expect(garlic.source, ItemSource.essentialsCheck);
      expect(garlic.quantity, Quantity.of(1, Unit.bulb));

      final ids = container
          .read(essentialSuggestionsProvider)
          .map((s) => s.productId);
      expect(ids, isNot(contains('garlic')));
      expect(ids, isNot(contains('tomato_paste')));
    });

    test('answering does not touch the cart, and can be changed', () {
      container
          .read(cartProvider.notifier)
          .addProducts(scenario.map(productById));
      final decisions = container.read(essentialDecisionsProvider.notifier);

      decisions.set('garlic', EssentialDecision.haveIt);
      expect(container.read(cartProvider).length, 8);
      expect(
        container
            .read(essentialSuggestionsProvider)
            .firstWhere((s) => s.productId == 'garlic')
            .decision,
        EssentialDecision.haveIt,
      );

      decisions.reset('garlic');
      expect(
        container
            .read(essentialSuggestionsProvider)
            .firstWhere((s) => s.productId == 'garlic')
            .decision,
        isNull,
      );
    });
  });
}
