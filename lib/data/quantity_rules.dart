import '../domain/quantity_engine.dart';
import '../domain/units.dart';

/// HEURISTICS for a 2-person household, weekly. Not verified needs.
/// Edit freely. Products not listed here get no estimate.
final kQuantityRules = <String, QuantityRule>{
  'chicken': QuantityRule(
    low: Quantity.of(900, Unit.g),
    high: Quantity.of(1.2, Unit.kg),
  ),
  'eggs': QuantityRule(
    low: Quantity.of(12, Unit.each),
    high: Quantity.of(12, Unit.each),
  ),
  'potatoes': QuantityRule(
    low: Quantity.of(1.5, Unit.kg),
    high: Quantity.of(2, Unit.kg),
  ),
  'tomatoes': QuantityRule(
    low: Quantity.of(1, Unit.kg),
    high: Quantity.of(1.5, Unit.kg),
  ),
  'onions': QuantityRule(
    low: Quantity.of(750, Unit.g),
    high: Quantity.of(1, Unit.kg),
  ),
  'bread': QuantityRule(
    low: Quantity.of(7, Unit.loaf),
    high: Quantity.of(10, Unit.loaf),
  ),
  'pasta': QuantityRule(
    low: Quantity.of(500, Unit.g),
    high: Quantity.of(500, Unit.g),
  ),
  'bananas': QuantityRule(
    low: Quantity.of(1, Unit.kg),
    high: Quantity.of(1.5, Unit.kg),
    mealDriven: false,
  ),
  'garlic': QuantityRule(
    low: Quantity.of(1, Unit.bulb),
    high: Quantity.of(1, Unit.bulb),
    fixed: true,
  ),
  'tomato_paste': QuantityRule(
    low: Quantity.of(70, Unit.g),
    high: Quantity.of(140, Unit.g),
    fixed: true,
  ),
};

QuantityRule? quantityRuleFor(String productId) => kQuantityRules[productId];

const kConsumptionEstimateProducts = {
  'chicken',
  'eggs',
  'bread',
  'pasta',
  'bananas',
};

const kConsumptionQuestions = {
  ...kConsumptionEstimateProducts,
  'garlic',
  'tomato_paste',
  'cooking_oil',
  'salt',
  'sugar',
};

QuantityEstimate? estimateFor(String productId, EstimateInputs inputs) {
  final rule = quantityRuleFor(productId);
  if (rule == null) return null;
  return estimateQuantity(
    rule,
    inputs,
    productId: productId,
    asksConsumption: kConsumptionEstimateProducts.contains(productId),
  );
}
