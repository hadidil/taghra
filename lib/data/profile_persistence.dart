import 'dart:convert';

import '../core/money.dart';
import '../domain/budget_mode.dart';
import '../domain/profile.dart';
import '../domain/restrictions.dart';
import 'local_store.dart';

const kProfileKey = 'taghra.profile.v1';

T? _enumOrNull<T extends Enum>(List<T> values, Object? name) {
  if (name is! String) return null;
  for (final v in values) {
    if (v.name == name) return v;
  }
  return null;
}

/// Unreadable or out-of-range values fall back to "unknown"/defaults.
HouseholdProfile loadProfile(LocalStore store) {
  final raw = store.read(kProfileKey);
  if (raw == null) return const HouseholdProfile();
  try {
    final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);

    final rawSize = j['householdSize'];
    final size =
        (rawSize is int && rawSize >= 1 && rawSize <= kMaxHouseholdSize)
        ? rawSize
        : null;

    final rawBudget = j['budgetCentimes'];
    final budget = (rawBudget is int && rawBudget > 0)
        ? Money.centimes(rawBudget)
        : const HouseholdProfile().budget;

    final rawNote = j['restrictionsNote'];
    final members = <HouseholdMember>[];
    final rules = <FoodRestriction>[];
    final consumption = <String, ConsumptionFrequency>{};
    bool invalidEnum(String key, List<Enum> values) =>
        j[key] != null && !values.any((value) => value.name == j[key]);
    if ((rawSize != null && size == null) ||
        rawBudget is! int ||
        rawBudget <= 0 ||
        (rawNote != null && rawNote is! String) ||
        invalidEnum('mealsAtHome', MealsAtHome.values) ||
        invalidEnum('cadence', ShoppingCadence.values) ||
        invalidEnum('budgetMode', BudgetMode.values) ||
        invalidEnum('grocerySetup', GrocerySetup.values) ||
        invalidEnum('restrictions', RestrictionsStatus.values) ||
        invalidEnum('shoppingFrequency', ShoppingFrequency.values) ||
        invalidEnum('shoppingSource', ShoppingSource.values) ||
        (j['rosterComplete'] != null && j['rosterComplete'] is! bool)) {
      store.reportCorruption(kProfileKey);
    }

    void readField(String key, void Function(Object value) read) {
      final value = j[key];
      if (value == null) return;
      try {
        read(value);
      } catch (_) {
        store.reportCorruption(kProfileKey);
      }
    }

    readField('members', (value) {
      final parsed = (value as List).map(_decodeMember).toList();
      if (parsed.length > kMaxHouseholdSize ||
          parsed.map((member) => member.id).toSet().length != parsed.length) {
        throw const FormatException('Invalid household members');
      }
      members.addAll(parsed);
    });
    readField('foodRestrictions', (value) {
      rules.addAll(_decodeRestrictions(value));
    });
    readField('consumption', (value) {
      consumption.addAll(
        Map<String, String>.from(value as Map).map(
          (id, frequency) =>
              MapEntry(id, ConsumptionFrequency.values.byName(frequency)),
        ),
      );
    });

    return HouseholdProfile(
      householdSize: size,
      budget: budget,
      budgetMode:
          _enumOrNull(BudgetMode.values, j['budgetMode']) ?? BudgetMode.fixed,
      mealsAtHome: _enumOrNull(MealsAtHome.values, j['mealsAtHome']),
      cadence: _enumOrNull(ShoppingCadence.values, j['cadence']),
      shoppingFrequency: _enumOrNull(
        ShoppingFrequency.values,
        j['shoppingFrequency'],
      ),
      shoppingSource: _enumOrNull(ShoppingSource.values, j['shoppingSource']),
      members: List.unmodifiable(members),
      rosterComplete: j['rosterComplete'] == true,
      consumption: Map.unmodifiable(consumption),
      restrictions:
          _enumOrNull(RestrictionsStatus.values, j['restrictions']) ??
          RestrictionsStatus.unanswered,
      restrictionsNote: rawNote is String ? rawNote : '',
      foodRestrictions: List.unmodifiable(rules),
      completedSetup: j['completedSetup'] == true,
      grocerySetup: _enumOrNull(GrocerySetup.values, j['grocerySetup']),
    );
  } catch (_) {
    store.reportCorruption(kProfileKey);
    return const HouseholdProfile();
  }
}

HouseholdMember _decodeMember(Object? value) {
  final j = value as Map;
  final id = j['id'] as String;
  if (id.trim().isEmpty) throw const FormatException('Invalid member ID');
  return HouseholdMember(
    id: id,
    name: j['name'] as String,
    role: MemberRole.values.byName(j['role'] as String),
    restrictions: RestrictionsStatus.values.byName(j['restrictions'] as String),
    foodRestrictions: List.unmodifiable(
      _decodeRestrictions(j['foodRestrictions']),
    ),
  );
}

List<FoodRestriction> _decodeRestrictions(Object? value) => [
  for (final j in value as List) _decodeRestriction(j as Map),
];

FoodRestriction _decodeRestriction(Map j) {
  final kind = RestrictionKind.values.byName(j['kind'] as String);
  final allergen = j['allergen'];
  final productId = j['productId'];
  if (allergen is String && productId == null) {
    return FoodRestriction.allergen(kind, Allergen.values.byName(allergen));
  }
  if (productId is String && productId.trim().isNotEmpty && allergen == null) {
    return FoodRestriction.product(kind, productId);
  }
  throw const FormatException('Invalid restriction target');
}

List<Map<String, String?>> _encodeRestrictions(List<FoodRestriction> values) =>
    [
      for (final value in values)
        {
          'kind': value.kind.name,
          'allergen': value.allergen?.name,
          'productId': value.productId,
        },
    ];

String encodeProfile(HouseholdProfile p) => jsonEncode({
  'householdSize': p.householdSize,
  'budgetCentimes': p.budget.centimes,
  'budgetMode': p.budgetMode.name,
  'mealsAtHome': p.mealsAtHome?.name,
  'cadence': p.cadence?.name,
  'shoppingFrequency': p.shoppingFrequency?.name,
  'shoppingSource': p.shoppingSource?.name,
  'consumption': p.consumption.map(
    (id, frequency) => MapEntry(id, frequency.name),
  ),
  'members': [
    for (final member in p.members)
      {
        'id': member.id,
        'name': member.name,
        'role': member.role.name,
        'restrictions': member.restrictions.name,
        'foodRestrictions': _encodeRestrictions(member.foodRestrictions),
      },
  ],
  'rosterComplete': p.rosterComplete,
  'restrictions': p.restrictions.name,
  'restrictionsNote': p.restrictionsNote,
  'foodRestrictions': _encodeRestrictions(p.foodRestrictions),
  'completedSetup': p.completedSetup,
  'grocerySetup': p.grocerySetup?.name,
});

Future<void> saveProfile(LocalStore store, HouseholdProfile p) {
  store.ensureWritable([kProfileKey]);
  return store.write(kProfileKey, encodeProfile(p));
}
