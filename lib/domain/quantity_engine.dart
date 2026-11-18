import '../core/money.dart';
import 'cart_item.dart';
import 'profile.dart';
import 'units.dart';

const kReferenceHouseholdSize = 2;

enum EstimateConfidence {
  low('Rough guess'),
  medium('Adjusted to your answers');

  const EstimateConfidence(this.label);
  final String label;
}

class EstimateInputs {
  const EstimateInputs({
    this.householdSize,
    this.mealsAtHome,
    this.cadence,
    this.shoppingFrequency,
    this.consumption = const {},
  });

  factory EstimateInputs.fromProfile(HouseholdProfile p) => EstimateInputs(
    householdSize: p.planningHouseholdSize,
    mealsAtHome: p.mealsAtHome,
    cadence: p.cadence,
    shoppingFrequency: p.shoppingFrequency,
    consumption: p.consumption,
  );

  final int? householdSize;
  final MealsAtHome? mealsAtHome;
  final ShoppingCadence? cadence;
  final ShoppingFrequency? shoppingFrequency;
  final Map<String, ConsumptionFrequency> consumption;

  @override
  bool operator ==(Object other) =>
      other is EstimateInputs &&
      other.householdSize == householdSize &&
      other.mealsAtHome == mealsAtHome &&
      other.cadence == cadence &&
      other.shoppingFrequency == shoppingFrequency &&
      other.consumption.length == consumption.length &&
      consumption.entries.every(
        (entry) => other.consumption[entry.key] == entry.value,
      );

  @override
  int get hashCode => Object.hash(
    householdSize,
    mealsAtHome,
    cadence,
    shoppingFrequency,
    Object.hashAllUnordered(
      consumption.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );
}

/// Heuristic weekly reference range for a two-person household.
class QuantityRule {
  QuantityRule({
    required this.low,
    required this.high,
    this.fixed = false,
    this.mealDriven = true,
  }) : assert(low.dimension == high.dimension),
       assert(low.amount > 0),
       assert(high.amount >= low.amount);

  final Quantity low;
  final Quantity high;
  final bool fixed;
  final bool mealDriven;
}

class QuantityEstimate {
  const QuantityEstimate({
    required this.low,
    required this.high,
    required this.confidence,
    required this.notes,
  });

  final Quantity low;
  final Quantity high;
  final EstimateConfidence confidence;
  final List<String> notes;

  String get explanation => notes.join(' ');

  Quantity preferredQuantity(ItemPriority priority) =>
      priority == ItemPriority.essential ? high : low;
}

int _mealsPercent(MealsAtHome? meals) => switch (meals) {
  MealsAtHome.some => 75,
  MealsAtHome.few => 50,
  _ => 100,
};

int _roundingStep(Dimension d) =>
    (d == Dimension.mass || d == Dimension.volume) ? 50 : 1;

/// Uses integer arithmetic. Consumption answers scale a reference range.
QuantityEstimate estimateQuantity(
  QuantityRule rule,
  EstimateInputs inputs, {
  String? productId,
  bool asksConsumption = false,
}) {
  if (rule.fixed) {
    return QuantityEstimate(
      low: rule.low,
      high: rule.high,
      confidence: EstimateConfidence.low,
      notes: const [
        'Fixed starting amount. Review this heuristic against the product you buy.',
      ],
    );
  }

  final size = inputs.householdSize ?? kReferenceHouseholdSize;
  final mealsPct = rule.mealDriven ? _mealsPercent(inputs.mealsAtHome) : 100;
  final shopping = inputs.shoppingFrequency;
  final days = shopping?.days ?? 7;
  final shops = shopping?.shops ?? 1;
  final topUp = inputs.cadence == ShoppingCadence.topUp;
  final capTopUp = topUp && days * 2 > 7 * shops;
  final cycleDays = capTopUp ? 7 : days;
  final cycleShops = capTopUp ? 2 : shops;
  final consumption = asksConsumption ? inputs.consumption[productId] : null;
  final consumptionPct = consumption?.planningPercent ?? 100;
  final numerator = size * mealsPct * cycleDays * consumptionPct;
  final denominator = kReferenceHouseholdSize * 100 * 7 * cycleShops * 100;

  Quantity scale(Quantity q) {
    if (numerator == denominator) return q;
    final scaled = roundedDivide(q.amount * numerator, denominator);
    final step = _roundingStep(q.dimension);
    final rounded = roundedDivide(scaled, step) * step;
    return Quantity.base(rounded == 0 ? step : rounded, q.dimension);
  }

  final notes = <String>[
    inputs.householdSize == null
        ? 'Household size not set, so $kReferenceHouseholdSize people are assumed.'
        : 'For ${inputs.householdSize} people.',
    if (rule.mealDriven)
      inputs.mealsAtHome == null
          ? 'Meals at home not set, so most meals are assumed.'
          : '${inputs.mealsAtHome!.label} at home.',
    if (shopping != null)
      'Shopping frequency: ${shopping.label}.'
    else if (!topUp)
      inputs.cadence == null ? 'Weekly shop assumed.' : 'Weekly shop.',
    if (topUp) 'Top-up estimates cover up to half a week.',
    if (asksConsumption)
      consumption == null
          ? 'Product frequency is unanswered. The reference rate is used.'
          : '${consumption.label} use scales the reference range to $consumptionPct%.',
    'Provisional heuristic. Review the amount before shopping.',
  ];

  final allKnown =
      inputs.householdSize != null &&
      (!rule.mealDriven || inputs.mealsAtHome != null) &&
      (inputs.cadence != null || shopping != null) &&
      (!asksConsumption || consumption != null);
  return QuantityEstimate(
    low: scale(rule.low),
    high: scale(rule.high),
    confidence: allKnown ? EstimateConfidence.medium : EstimateConfidence.low,
    notes: notes,
  );
}
