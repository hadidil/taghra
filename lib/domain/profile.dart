import '../core/money.dart';

const kMaxHouseholdSize = 12;

enum MealsAtHome {
  most('Most meals'),
  some('Some meals'),
  few('Few meals');

  const MealsAtHome(this.label);
  final String label;
}

enum ShoppingCadence {
  weekly('Weekly shop'),
  topUp('Top-up shop');

  const ShoppingCadence(this.label);
  final String label;
}

/// "unanswered" is NOT the same as "none". Unanswered stays unknown.
enum RestrictionsStatus { unanswered, none, hasRestrictions }

class HouseholdProfile {
  const HouseholdProfile({
    this.householdSize,
    this.budget = const Money.centimes(35000),
    this.mealsAtHome,
    this.cadence,
    this.restrictions = RestrictionsStatus.unanswered,
    this.restrictionsNote = '',
    this.completedSetup = false,
  });

  /// Null means "not sure".
  final int? householdSize;

  /// Planning limit in MAD. Default is the 350 MAD acceptance scenario.
  final Money budget;

  final MealsAtHome? mealsAtHome;
  final ShoppingCadence? cadence;
  final RestrictionsStatus restrictions;

  /// Free text for the person's own reference. Not used to filter anything.
  final String restrictionsNote;

  /// True once the person has saved this screen at least once.
  final bool completedSetup;
}
