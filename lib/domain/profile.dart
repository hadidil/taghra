import '../core/money.dart';
import 'budget_mode.dart';
import 'product.dart';
import 'restrictions.dart';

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

enum ShoppingFrequency {
  twiceWeekly('Twice a week', 7, 2),
  weekly('Once a week', 7),
  fortnightly('Every two weeks', 14),
  monthly('About once a month', 28);

  const ShoppingFrequency(this.label, this.days, [this.shops = 1]);
  final String label;
  final int days;
  final int shops;
}

enum ShoppingSource {
  souk('Souk or market'),
  hanout('Hanout or neighbourhood shop'),
  supermarket('Supermarket'),
  other('Other source');

  const ShoppingSource(this.label);
  final String label;
}

enum ConsumptionFrequency {
  daily('Daily', 100),
  severalWeekly('Several times a week', 75),
  weekly('About once a week', 50),
  occasional('Occasionally', 25);

  const ConsumptionFrequency(this.label, this.planningPercent);
  final String label;

  /// Relative scale of a reference range, not an amount per occasion.
  final int planningPercent;
}

enum MemberRole {
  unknown('Not specified'),
  adult('Adult'),
  child('Child');

  const MemberRole(this.label);
  final String label;
}

/// "unanswered" is NOT the same as "none". Unanswered stays unknown.
enum RestrictionsStatus { unanswered, none, hasRestrictions }

enum GrocerySetup { manual, smart }

class HouseholdMember {
  const HouseholdMember({
    required this.id,
    this.name = '',
    this.role = MemberRole.unknown,
    this.restrictions = RestrictionsStatus.unanswered,
    this.foodRestrictions = const [],
  });

  final String id;
  final String name;
  final MemberRole role;
  final RestrictionsStatus restrictions;
  final List<FoodRestriction> foodRestrictions;
}

class HouseholdProfile {
  const HouseholdProfile({
    this.householdSize,
    this.budget = const Money.centimes(35000),
    this.budgetMode = BudgetMode.fixed,
    this.mealsAtHome,
    this.cadence,
    this.shoppingFrequency,
    this.shoppingSource,
    this.consumption = const {},
    this.members = const [],
    this.rosterComplete = false,
    this.restrictions = RestrictionsStatus.unanswered,
    this.restrictionsNote = '',
    this.foodRestrictions = const [],
    this.completedSetup = false,
    this.grocerySetup,
  });

  /// Null means "not sure".
  final int? householdSize;

  /// Planning limit in MAD. Default is the 350 MAD acceptance scenario.
  final Money budget;
  final BudgetMode budgetMode;
  final GrocerySetup? grocerySetup;

  HouseholdProfile withBudget(BudgetMode mode, Money limit) => HouseholdProfile(
    householdSize: householdSize,
    budget: limit,
    budgetMode: mode,
    mealsAtHome: mealsAtHome,
    cadence: cadence,
    shoppingFrequency: shoppingFrequency,
    shoppingSource: shoppingSource,
    consumption: consumption,
    members: members,
    rosterComplete: rosterComplete,
    restrictions: restrictions,
    restrictionsNote: restrictionsNote,
    foodRestrictions: foodRestrictions,
    completedSetup: completedSetup,
    grocerySetup: grocerySetup,
  );

  HouseholdProfile withGrocerySetup({
    required GrocerySetup path,
    required int? size,
    required ShoppingCadence? shopCadence,
    required RestrictionsStatus restrictionStatus,
    required List<FoodRestriction> rules,
    required Money limit,
    required BudgetMode mode,
  }) => HouseholdProfile(
    householdSize: size,
    budget: limit,
    budgetMode: mode,
    mealsAtHome: mealsAtHome,
    cadence: shopCadence,
    shoppingFrequency: shoppingFrequency,
    shoppingSource: shoppingSource,
    consumption: consumption,
    members: members,
    rosterComplete: rosterComplete,
    restrictions: restrictionStatus,
    restrictionsNote: restrictionsNote,
    foodRestrictions: rules,
    completedSetup: completedSetup || path == GrocerySetup.smart,
    grocerySetup: path,
  );

  final MealsAtHome? mealsAtHome;
  final ShoppingCadence? cadence;
  final ShoppingFrequency? shoppingFrequency;
  final ShoppingSource? shoppingSource;
  final Map<String, ConsumptionFrequency> consumption;
  final List<HouseholdMember> members;
  final bool rosterComplete;
  final RestrictionsStatus restrictions;
  final List<FoodRestriction> foodRestrictions;

  int? get planningHouseholdSize =>
      householdSize ??
      (rosterComplete && members.isNotEmpty ? members.length : null);

  /// Free text for the person's own reference. Not used to filter anything.
  final String restrictionsNote;

  /// True once the person has saved this screen at least once.
  final bool completedSetup;

  Iterable<({String member, FoodRestriction rule})>
  get activeRestrictions sync* {
    if (restrictions == RestrictionsStatus.hasRestrictions) {
      for (final rule in foodRestrictions) {
        yield (member: 'Household', rule: rule);
      }
    }
    for (var index = 0; index < members.length; index++) {
      final member = members[index];
      if (member.restrictions != RestrictionsStatus.hasRestrictions) continue;
      for (final rule in member.foodRestrictions) {
        yield (
          member: member.name.isEmpty ? 'Member ${index + 1}' : member.name,
          rule: rule,
        );
      }
    }
  }

  bool get hasUnansweredRestrictions =>
      restrictions == RestrictionsStatus.unanswered ||
      members.any(
        (member) => member.restrictions == RestrictionsStatus.unanswered,
      );

  bool get hasConfirmedRestrictions =>
      restrictions == RestrictionsStatus.hasRestrictions ||
      members.any(
        (member) => member.restrictions == RestrictionsStatus.hasRestrictions,
      );

  bool hasRestrictionMatch(Product product) =>
      activeRestrictions.any((entry) => entry.rule.matches(product));
}
