import 'dart:convert';

import '../core/money.dart';
import '../domain/profile.dart';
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
    bool invalidEnum(String key, List<Enum> values) =>
        j[key] != null && !values.any((value) => value.name == j[key]);
    if ((rawSize != null && size == null) ||
        rawBudget is! int ||
        rawBudget <= 0 ||
        (rawNote != null && rawNote is! String) ||
        invalidEnum('mealsAtHome', MealsAtHome.values) ||
        invalidEnum('cadence', ShoppingCadence.values) ||
        invalidEnum('restrictions', RestrictionsStatus.values)) {
      store.reportCorruption(kProfileKey);
    }

    return HouseholdProfile(
      householdSize: size,
      budget: budget,
      mealsAtHome: _enumOrNull(MealsAtHome.values, j['mealsAtHome']),
      cadence: _enumOrNull(ShoppingCadence.values, j['cadence']),
      restrictions:
          _enumOrNull(RestrictionsStatus.values, j['restrictions']) ??
          RestrictionsStatus.unanswered,
      restrictionsNote: rawNote is String ? rawNote : '',
      completedSetup: j['completedSetup'] == true,
    );
  } catch (_) {
    store.reportCorruption(kProfileKey);
    return const HouseholdProfile();
  }
}

Future<void> saveProfile(LocalStore store, HouseholdProfile p) {
  store.ensureWritable([kProfileKey]);
  return store.write(
    kProfileKey,
    jsonEncode({
      'householdSize': p.householdSize,
      'budgetCentimes': p.budget.centimes,
      'mealsAtHome': p.mealsAtHome?.name,
      'cadence': p.cadence?.name,
      'restrictions': p.restrictions.name,
      'restrictionsNote': p.restrictionsNote,
      'completedSetup': p.completedSetup,
    }),
  );
}
