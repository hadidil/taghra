import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/quantity_rules.dart';
import 'package:taghra/data/seed_products.dart';
import 'package:taghra/domain/profile.dart';
import 'package:taghra/domain/quantity_engine.dart';
import 'package:taghra/domain/units.dart';

QuantityEstimate est(
  String id, [
  EstimateInputs inputs = const EstimateInputs(),
]) => estimateQuantity(quantityRuleFor(id)!, inputs);

void main() {
  test('every rule points at a real product with a sane range', () {
    final ids = kSeedProducts.map((p) => p.id).toSet();
    for (final entry in kQuantityRules.entries) {
      expect(ids, contains(entry.key));
      expect(entry.value.low.compareTo(entry.value.high) <= 0, isTrue);
    }
  });

  group('unknown answers use the reference household', () {
    test('matches the acceptance scenario exactly', () {
      expect(est('chicken').low, Quantity.of(900, Unit.g));
      expect(est('chicken').high, Quantity.of(1.2, Unit.kg));
      expect(est('eggs').low, Quantity.of(12, Unit.each));
      expect(est('potatoes').low, Quantity.of(1.5, Unit.kg));
      expect(est('bread').low, Quantity.of(7, Unit.loaf));
      expect(est('bread').high, Quantity.of(10, Unit.loaf));
      expect(est('pasta').low, Quantity.of(500, Unit.g));
    });

    test('says what it assumed and never claims certainty', () {
      final e = est('chicken');
      expect(e.confidence, EstimateConfidence.low);
      expect(e.explanation, contains('2 people are assumed'));
      expect(e.explanation, contains('Provisional heuristic'));
    });
  });

  group('scaling', () {
    test('household size scales the range', () {
      const four = EstimateInputs(householdSize: 4);
      expect(est('chicken', four).low, Quantity.of(1800, Unit.g));
      expect(est('chicken', four).high, Quantity.of(2400, Unit.g));
      expect(est('eggs', four).low, Quantity.of(24, Unit.each));

      const one = EstimateInputs(householdSize: 1);
      expect(est('chicken', one).low, Quantity.of(450, Unit.g));
      expect(est('eggs', one).low, Quantity.of(6, Unit.each));
    });

    test('masses round to 50 g and counts to whole items', () {
      const three = EstimateInputs(householdSize: 3);
      // 750 g * 3 / 2 = 1125 g, rounded half up to 1150 g.
      expect(est('onions', three).low, Quantity.of(1150, Unit.g));
      expect(est('onions', three).high, Quantity.of(1500, Unit.g));
      // 7 loaves * 3 / 2 = 10.5, rounded half up to 11.
      expect(est('bread', three).low, Quantity.of(11, Unit.loaf));
      expect(est('bread', three).high, Quantity.of(15, Unit.loaf));
      expect(est('eggs', three).low, Quantity.of(18, Unit.each));
    });

    test('fewer meals at home and top-up shops reduce the range', () {
      const fewMeals = EstimateInputs(
        householdSize: 2,
        mealsAtHome: MealsAtHome.few,
      );
      expect(est('chicken', fewMeals).low, Quantity.of(450, Unit.g));

      const topUp = EstimateInputs(
        householdSize: 2,
        cadence: ShoppingCadence.topUp,
      );
      expect(est('chicken', topUp).low, Quantity.of(450, Unit.g));
      expect(est('chicken', topUp).high, Quantity.of(600, Unit.g));

      const some = EstimateInputs(
        householdSize: 2,
        mealsAtHome: MealsAtHome.some,
      );
      expect(est('pasta', some).low, Quantity.of(400, Unit.g)); // 375 -> 400
    });

    test('meals at home do not affect items that are not meal-driven', () {
      const fewMeals = EstimateInputs(
        householdSize: 2,
        mealsAtHome: MealsAtHome.few,
      );
      expect(est('bananas', fewMeals).low, Quantity.of(1, Unit.kg));
      expect(est('bananas', fewMeals).high, Quantity.of(1.5, Unit.kg));
    });

    test('fixed items never scale', () {
      const big = EstimateInputs(
        householdSize: 8,
        mealsAtHome: MealsAtHome.most,
        cadence: ShoppingCadence.weekly,
      );
      expect(est('garlic', big).low, Quantity.of(1, Unit.bulb));
      expect(est('tomato_paste', big).low, Quantity.of(70, Unit.g));
      expect(est('tomato_paste', big).high, Quantity.of(140, Unit.g));
      expect(est('garlic', big).confidence, EstimateConfidence.low);
      expect(est('garlic', big).explanation, contains('Fixed starting amount'));
    });

    test('an estimate never rounds down to zero', () {
      const tiny = EstimateInputs(
        householdSize: 1,
        mealsAtHome: MealsAtHome.few,
        cadence: ShoppingCadence.topUp,
      );
      for (final id in kQuantityRules.keys) {
        final e = est(id, tiny);
        expect(e.low.amount, greaterThan(0), reason: id);
        expect(e.low.compareTo(e.high) <= 0, isTrue, reason: id);
      }
    });
  });

  group('confidence', () {
    test('medium only when every relevant answer is known', () {
      const all = EstimateInputs(
        householdSize: 3,
        mealsAtHome: MealsAtHome.most,
        cadence: ShoppingCadence.weekly,
      );
      expect(est('chicken', all).confidence, EstimateConfidence.medium);

      const sizeOnly = EstimateInputs(householdSize: 3);
      expect(est('chicken', sizeOnly).confidence, EstimateConfidence.low);
    });

    test('meals at home are not required for non meal-driven items', () {
      const noMeals = EstimateInputs(
        householdSize: 3,
        cadence: ShoppingCadence.weekly,
      );
      expect(est('bananas', noMeals).confidence, EstimateConfidence.medium);
      expect(est('chicken', noMeals).confidence, EstimateConfidence.low);
    });

    test('inputs compare by value', () {
      expect(
        const EstimateInputs(householdSize: 2),
        const EstimateInputs(householdSize: 2),
      );
      expect(
        const EstimateInputs(householdSize: 2) ==
            const EstimateInputs(householdSize: 3),
        isFalse,
      );
    });
  });
}
