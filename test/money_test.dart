import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/core/money.dart';

void main() {
  group('Money.parse', () {
    test('parses whole and decimal amounts', () {
      expect(Money.parse('12').centimes, 1200);
      expect(Money.parse('12.5').centimes, 1250);
      expect(Money.parse('12.50').centimes, 1250);
      expect(Money.parse('12,50').centimes, 1250);
      expect(Money.parse(' 0.05 ').centimes, 5);
    });

    test('rejects invalid input', () {
      for (final bad in ['', 'abc', '1.234', '-5', '1..2', '12 MAD']) {
        expect(() => Money.parse(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('Money arithmetic', () {
    test('adds without floating point errors', () {
      expect(Money.parse('0.10') + Money.parse('0.20'), Money.parse('0.30'));
    });

    test('subtracts and can go negative (over budget)', () {
      final remaining = Money.parse('350') - Money.parse('362.40');
      expect(remaining.isNegative, isTrue);
      expect(remaining.toString(), '-12.40 MAD');
    });

    test('multiplies by an integer', () {
      expect(Money.parse('2.50') * 3, Money.parse('7.50'));
    });

    test('formats with two decimals', () {
      expect(Money.parse('9').toString(), '9.00 MAD');
      expect(Money.centimes(5).toString(), '0.05 MAD');
    });
  });

  group('roundedDivide', () {
    test('rounds half up', () {
      expect(roundedDivide(1, 3), 0);
      expect(roundedDivide(2, 3), 1);
      expect(roundedDivide(1, 2), 1);
      expect(roundedDivide(10, 4), 3);
      expect(roundedDivide(0, 5), 0);
    });
  });
}
