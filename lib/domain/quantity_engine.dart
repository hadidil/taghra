import '../core/money.dart';
import 'profile.dart';
import 'units.dart';

/// The household the reference amounts were written for.
const kReferenceHouseholdSize = 2;

enum EstimateConfidence {
  low('Rough guess'),
  medium('Adjusted to your answers');

  const EstimateConfidence(this.label);
  final String label;
}

class EstimateInputs {
  const EstimateInputs({this.householdSize, this.mealsAtHome, this.cadence});

  factory EstimateInputs.fromProfile(HouseholdProfile p) => EstimateInputs(
    householdSize: p.householdSize,
    mealsAtHome: p.mealsAtHome,
    cadence: p.cadence,
  );

  /// Null means unknown. Unknown is never treated as a confirmed answer.
  final int? householdSize;
  final MealsAtHome? mealsAtHome;
  final ShoppingCadence? cadence;

  @override
  bool operator ==(Object other) =>
      other is EstimateInputs &&
      other.householdSize == householdSize &&
      other.mealsAtHome == mealsAtHome &&
      other.cadence == cadence;

  @override
  int get hashCode => Object.hash(householdSize, mealsAtHome, cadence);
}

/// A reference weekly range for a household of [kReferenceHouseholdSize].
/// These are heuristics, not verified needs.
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

  /// Fixed items (a bulb of garlic, a small can) do not scale.
  final bool fixed;

  /// Whether "meals at home" affects this item.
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
}

int _mealsPercent(MealsAtHome? meals) {
  if (meals == MealsAtHome.some) return 75;
  if (meals == MealsAtHome.few) return 50;
  return 100; // most meals, or unknown (reference assumption)
}

int _cadencePercent(ShoppingCadence? cadence) =>
    cadence == ShoppingCadence.topUp ? 50 : 100;

int _roundingStep(Dimension d) =>
    (d == Dimension.mass || d == Dimension.volume) ? 50 : 1;

/// Pure and deterministic. Integer arithmetic only.
QuantityEstimate estimateQuantity(QuantityRule rule, EstimateInputs inputs) {
  if (rule.fixed) {
    return QuantityEstimate(
      low: rule.low,
      high: rule.high,
      confidence: EstimateConfidence.low,
      notes: const [
        'Fixed starting amount, not scaled to your household.',
        'Heuristic, not a verified need.',
      ],
    );
  }

  final size = inputs.householdSize ?? kReferenceHouseholdSize;
  final mealsPct = rule.mealDriven ? _mealsPercent(inputs.mealsAtHome) : 100;
  final cadencePct = _cadencePercent(inputs.cadence);

  final numerator = size * mealsPct * cadencePct;
  final denominator = kReferenceHouseholdSize * 100 * 100;

  Quantity scale(Quantity q) {
    if (numerator == denominator) return q;
    final scaled = roundedDivide(q.amount * numerator, denominator);
    final step = _roundingStep(q.dimension);
    var rounded = roundedDivide(scaled, step) * step;
    if (rounded == 0) rounded = step;
    return Quantity.base(rounded, q.dimension);
  }

  final notes = <String>[
    inputs.householdSize == null
        ? 'Household size not set, so $kReferenceHouseholdSize people are assumed.'
        : 'For ${inputs.householdSize} people.',
  ];
  if (rule.mealDriven) {
    final m = inputs.mealsAtHome;
    notes.add(
      m == null
          ? 'Meals at home not set, so most meals are assumed.'
          : '${m.label} at home.',
    );
  }
  final c = inputs.cadence;
  notes.add(
    c == null
        ? 'Shop type not set, so a weekly shop is assumed.'
        : (c == ShoppingCadence.weekly
              ? 'Weekly shop.'
              : 'Top-up shop, so about half a week.'),
  );
  notes.add('Heuristic starting point, not a verified need.');

  final allKnown =
      inputs.householdSize != null &&
      (!rule.mealDriven || inputs.mealsAtHome != null) &&
      inputs.cadence != null;

  return QuantityEstimate(
    low: scale(rule.low),
    high: scale(rule.high),
    confidence: allKnown ? EstimateConfidence.medium : EstimateConfidence.low,
    notes: notes,
  );
}
