import '../domain/units.dart';

class StarterQuantity {
  const StarterQuantity(this.low, this.high);
  final Quantity low;
  final Quantity high;
}

/// PLACEHOLDER hypotheses for a 2-person household, from the acceptance
/// scenario. Not verified needs. The estimation engine will replace this.
final kPlaceholderStarterQuantities = <String, StarterQuantity>{
  'chicken': StarterQuantity(
    Quantity.of(900, Unit.g),
    Quantity.of(1.2, Unit.kg),
  ),
  'eggs': StarterQuantity(
    Quantity.of(12, Unit.each),
    Quantity.of(12, Unit.each),
  ),
  'potatoes': StarterQuantity(
    Quantity.of(1.5, Unit.kg),
    Quantity.of(2, Unit.kg),
  ),
  'tomatoes': StarterQuantity(
    Quantity.of(1, Unit.kg),
    Quantity.of(1.5, Unit.kg),
  ),
  'onions': StarterQuantity(Quantity.of(750, Unit.g), Quantity.of(1, Unit.kg)),
  'bread': StarterQuantity(
    Quantity.of(7, Unit.loaf),
    Quantity.of(10, Unit.loaf),
  ),
  'pasta': StarterQuantity(Quantity.of(500, Unit.g), Quantity.of(500, Unit.g)),
  'bananas': StarterQuantity(
    Quantity.of(1, Unit.kg),
    Quantity.of(1.5, Unit.kg),
  ),
  'garlic': StarterQuantity(
    Quantity.of(1, Unit.bulb),
    Quantity.of(1, Unit.bulb),
  ),
  'tomato_paste': StarterQuantity(
    Quantity.of(70, Unit.g),
    Quantity.of(140, Unit.g),
  ),
};
