import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/profile_persistence.dart';
import '../../domain/profile.dart';

class Profile extends Notifier<HouseholdProfile> {
  @override
  HouseholdProfile build() => loadProfile(ref.read(localStoreProvider));

  void save(HouseholdProfile next) {
    state = next;
    saveProfile(ref.read(localStoreProvider), next);
  }
}

final profileProvider = NotifierProvider<Profile, HouseholdProfile>(
  Profile.new,
);
