import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';
import 'package:taghra/domain/pack_price.dart';
import 'package:taghra/domain/units.dart';

void main() {
  group('Quantity', () {
    test('converts to base units exactly', () {
      expect(Quantity.of(1.5, Unit.kg).amount, 1500);
      expect(Quantity.of(0.1, Unit.kg).amount, 100);
      expect(Quantity.of(2, Unit.l).amount, 2000);
      expect(Quantity.of(12, Unit.each).amount, 12);
    });

    test('adds compatible units', () {
      expect(
        Quantity.of(1.5, Unit.kg) + Quantity.of(500, Unit.g),
        Quantity.of(2, Unit.kg),
      );
    });

    test('refuses incompatible dimensions', () {
      final bulb = Quantity.of(1, Unit.bulb);
      final grams = Quantity.of(50, Unit.g);
      expect(() => bulb + grams, throwsA(isA<IncompatibleUnitsException>()));
      expect(
        () => bulb.convertTo(Unit.g),
        throwsA(isA<IncompatibleUnitsException>()),
      );
      expect(
        () => Quantity.of(1, Unit.loaf) + Quantity.of(1, Unit.each),
        throwsA(isA<IncompatibleUnitsException>()),
      );
      expect(
        () => Quantity.of(1, Unit.kg).compareTo(Quantity.of(1, Unit.l)),
        throwsA(isA<IncompatibleUnitsException>()),
      );
    });

    test('pantry subtraction never goes below zero', () {
      final needed = Quantity.of(500, Unit.g);
      expect(
        needed.minusFloorZero(Quantity.of(200, Unit.g)),
        Quantity.of(300, Unit.g),
      );
      expect(
        needed.minusFloorZero(Quantity.of(2, Unit.kg)),
        Quantity.of(0, Unit.g),
      );
    });

    test('converts for display', () {
      expect(Quantity.of(1500, Unit.g).convertTo(Unit.kg), 1.5);
    });

    test('formats readably', () {
      expect(Quantity.of(1500, Unit.g).format(), '1.5 kg');
      expect(Quantity.of(900, Unit.g).format(), '900 g');
      expect(Quantity.of(2, Unit.kg).format(), '2 kg');
      expect(Quantity.of(12, Unit.each).format(), '12 each');
      expect(Quantity.of(0, Unit.g).format(), '0 g');
      expect(Quantity.of(1.25, Unit.l).format(), '1.25 L');
    });
  });

  group('PackPrice', () {
    test('cost of a partial quantity of loose produce', () {
      // Tomatoes at 12.00 MAD per kg; buying 750 g.
      final tomatoes = PackPrice(
        price: Money.parse('12'),
        packSize: Quantity.of(1, Unit.kg),
      );
      expect(tomatoes.costFor(Quantity.of(750, Unit.g)), Money.parse('9'));
    });

    test('normalizes a small pack to price per kg', () {
      // 70 g tomato paste at 3.50 MAD is 50.00 MAD per kg.
      final paste = PackPrice(
        price: Money.parse('3.50'),
        packSize: Quantity.of(70, Unit.g),
      );
      expect(paste.pricePer(Unit.kg), Money.parse('50'));
    });

    test('rounds to the nearest centime', () {
      // 1.00 MAD for 3 pieces: 1 piece is 0.33, 2 pieces is 0.67.
      final threePack = PackPrice(
        price: Money.parse('1'),
        packSize: Quantity.of(3, Unit.each),
      );
      expect(threePack.costFor(Quantity.of(1, Unit.each)), Money.parse('0.33'));
      expect(threePack.costFor(Quantity.of(2, Unit.each)), Money.parse('0.67'));
    });

    test('refuses to price across dimensions', () {
      final garlic = PackPrice(
        price: Money.parse('2'),
        packSize: Quantity.of(1, Unit.bulb),
      );
      expect(
        () => garlic.costFor(Quantity.of(50, Unit.g)),
        throwsA(isA<IncompatibleUnitsException>()),
      );
    });

    test('compares two pack sizes by unit price', () {
      final small = PackPrice(
        price: Money.parse('3.50'),
        packSize: Quantity.of(70, Unit.g),
      );
      final large = PackPrice(
        price: Money.parse('15'),
        packSize: Quantity.of(400, Unit.g),
      );
      // Per kg: small 50.00, large 37.50.
      expect(large.pricePer(Unit.kg) < small.pricePer(Unit.kg), isTrue);
    });
  });
}
