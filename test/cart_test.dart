import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/cart_item.dart';
import 'package:taghra/domain/units.dart';
import 'package:taghra/features/cart/cart_provider.dart';

const scenarioIds = [
  'chicken',
  'eggs',
  'potatoes',
  'tomatoes',
  'onions',
  'bread',
  'pasta',
  'bananas',
  'garlic',
  'tomato_paste',
];

void main() {
  late ProviderContainer container;
  late Cart cart;

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    cart = container.read(cartProvider.notifier);
  });

  List<CartItem> items() => container.read(cartProvider);
  CartItem item(String id) => items().firstWhere((i) => i.productId == id);

  test('acceptance scenario: exactly the 10 confirmed products', () {
    cart.addProducts(scenarioIds.map(productById));

    expect(items().length, 10);
    expect(items().map((i) => i.productId).toSet(), scenarioIds.toSet());
    expect(item('chicken').quantity, Quantity.of(900, Unit.g));
    expect(item('eggs').quantity, Quantity.of(12, Unit.each));
    expect(item('bread').quantity, Quantity.of(7, Unit.loaf));
    expect(item('garlic').quantity, Quantity.of(1, Unit.bulb));
    expect(item('chicken').rangeHigh, Quantity.of(1.2, Unit.kg));
    expect(items().every((i) => !i.quantityEdited), isTrue);
  });

  test('adding again does not duplicate or overwrite edited items', () {
    cart.addProducts([productById('chicken')]);
    cart.increase('chicken');
    final added = cart.addProducts([
      productById('chicken'),
      productById('eggs'),
    ]);

    expect(added, 1);
    expect(items().length, 2);
    expect(item('chicken').quantity, Quantity.of(950, Unit.g));
    expect(item('chicken').quantityEdited, isTrue);
  });

  test('products without a starting estimate stay unknown', () {
    cart.addProducts([productById('rice')]);
    expect(item('rice').quantity, Quantity.of(1, Unit.each));
    expect(item('rice').rangeLow, isNull);
    expect(item('rice').rangeHigh, isNull);
  });

  test('step sizes: 50 g below 1 kg, 100 g from 1 kg, 1 for countable', () {
    cart.addProducts([
      productById('chicken'),
      productById('potatoes'),
      productById('eggs'),
    ]);
    cart.increase('chicken');
    cart.increase('potatoes');
    cart.increase('eggs');

    expect(item('chicken').quantity, Quantity.of(950, Unit.g));
    expect(item('potatoes').quantity, Quantity.of(1.6, Unit.kg));
    expect(item('eggs').quantity, Quantity.of(13, Unit.each));
  });

  test('decrease never reaches zero', () {
    cart.addProducts([productById('garlic'), productById('tomato_paste')]);

    cart.decrease('garlic');
    expect(item('garlic').quantity, Quantity.of(1, Unit.bulb));
    expect(item('garlic').quantityEdited, isFalse);

    cart.decrease('tomato_paste'); // 70 g -> 20 g
    expect(item('tomato_paste').quantity, Quantity.of(20, Unit.g));
    cart.decrease('tomato_paste'); // would go below zero: unchanged
    expect(item('tomato_paste').quantity, Quantity.of(20, Unit.g));
  });

  test('priority can be changed without touching the quantity', () {
    cart.addProducts([productById('chicken')]);
    cart.setPriority('chicken', ItemPriority.essential);

    expect(item('chicken').priority, ItemPriority.essential);
    expect(item('chicken').quantity, Quantity.of(900, Unit.g));
    expect(item('chicken').quantityEdited, isFalse);
  });

  test('remove and restore keep the original position', () {
    cart.addProducts([
      productById('chicken'),
      productById('eggs'),
      productById('milk'),
    ]);
    final removed = cart.remove('eggs')!;
    expect(items().map((i) => i.productId), ['chicken', 'milk']);

    cart.restore(removed.item, removed.index);
    expect(items().map((i) => i.productId), ['chicken', 'eggs', 'milk']);
  });
}
