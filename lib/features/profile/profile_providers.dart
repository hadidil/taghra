import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/persistence.dart';
import '../../data/save_coordinator.dart';
import '../../data/profile_persistence.dart';
import '../../domain/profile.dart';

class Profile extends Notifier<HouseholdProfile> {
  @override
  HouseholdProfile build() => loadProfile(ref.read(localStoreProvider));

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
