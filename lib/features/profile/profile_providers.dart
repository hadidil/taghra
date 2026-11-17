import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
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
}

final profileProvider = NotifierProvider<Profile, HouseholdProfile>(
  Profile.new,
);
