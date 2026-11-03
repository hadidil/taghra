import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/product.dart';
import 'package:taghra/domain/product_preference.dart';
import 'package:taghra/features/shop/product_preferences.dart';

void main() {
  Product byId(String id) => kSeedProducts.firstWhere((p) => p.id == id);

  group('search', () {
    test('finds the same product by French, Darija and Arabic names', () {
      final chicken = byId('chicken');
      expect(chicken.matches('poulet'), isTrue);
      expect(chicken.matches('djaj'), isTrue);
      expect(chicken.matches('دجاج'), isTrue);
    });

    test('ignores accents and case', () {
      expect(byId('pasta').matches('PATES'), isTrue);
      expect(byId('pasta').matches('pâtes'), isTrue);
    });

    test('does not match unrelated products', () {
      expect(byId('chicken').matches('banane'), isFalse);
    });

    test('empty query matches everything', () {
      expect(byId('chicken').matches(''), isTrue);
    });
  });

  group('preferences', () {
    test('unselected products are unknown, not disliked', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(productPreferencesProvider)['chicken'], isNull);
    });

    test('set and clear a preference', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(productPreferencesProvider.notifier);

      notifier.set('chicken', ProductPreference.buyRegularly);
      expect(
        container.read(productPreferencesProvider)['chicken'],
        ProductPreference.buyRegularly,
      );

      notifier.clear('chicken');
      expect(container.read(productPreferencesProvider)['chicken'], isNull);
    });
  });
}
