import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/local_store.dart';
import '../../data/persistence.dart';
import '../../data/save_coordinator.dart';
import '../../data/profile_persistence.dart';
import '../../domain/profile.dart';
import '../../domain/budget_mode.dart';
import '../../domain/restrictions.dart';

class Profile extends Notifier<HouseholdProfile> {
  @override
  HouseholdProfile build() => loadProfile(ref.read(localStoreProvider));

  Future<bool> startManualShopping() => saveWithCity(
    state.withGrocerySetup(
      path: GrocerySetup.manual,
      size: state.householdSize,
      shopCadence: state.cadence,
      restrictionStatus: state.restrictions,
      rules: state.foodRestrictions,
      limit: state.budget,
      mode: state.budgetMode,
    ),
    ref.read(priceCityProvider) ?? '',
  );

  Future<bool> saveQuickSetup({
    required int? size,
    required ShoppingCadence? cadence,
    required RestrictionsStatus restrictions,
    required List<FoodRestriction> rules,
    required Money? budget,
    required String city,
  }) {
    final firstProfile = ref.read(localStoreProvider).read(kProfileKey) == null;
    return saveWithCity(
      state.withGrocerySetup(
        path: GrocerySetup.smart,
        size: size,
        shopCadence: cadence,
        restrictionStatus: restrictions,
        rules: List.unmodifiable(rules),
        limit: budget ?? state.budget,
        mode: budget != null
            ? BudgetMode.fixed
            : firstProfile
            ? BudgetMode.estimate
            : state.budgetMode,
      ),
      city,
    );
  }

  Future<bool> save(HouseholdProfile next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    return ref
        .read(saveCoordinatorProvider)
        .save(() => saveProfile(store, next));
  }

  Future<bool> saveWithCity(HouseholdProfile next, String city) {
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    final store = ref.read(localStoreProvider);
    final nextCity = city.trim().isEmpty ? null : city.trim();
    return coordinator.save(() async {
      store.ensureWritable([kProfileKey, kCityKey]);
      await store.writeBatch({
        kProfileKey: encodeProfile(next),
        kCityKey: nextCity,
      });
      state = next;
      ref.read(priceCityProvider.notifier)._publish(nextCity);
    }, exclusive: true);
  }
}

final profileProvider = NotifierProvider<Profile, HouseholdProfile>(
  Profile.new,
);

class PriceCity extends Notifier<String?> {
  @override
  String? build() => loadPriceCity(ref.read(localStoreProvider));

  void _publish(String? city) => state = city;

  Future<bool> set(String city) {
    final trimmed = city.trim();
    final next = trimmed.isEmpty ? null : trimmed;
    final coordinator = ref.read(saveCoordinatorProvider);
    coordinator.checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    return coordinator.save(() => savePriceCity(store, next));
  }
}

final priceCityProvider = NotifierProvider<PriceCity, String?>(PriceCity.new);
