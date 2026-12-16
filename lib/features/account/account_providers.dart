import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth_repository.dart';
import '../../data/cloud_grocery_repository.dart';
import '../../domain/account.dart';

/// Replaced in main.dart when Supabase is configured.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => NoAuthRepository(),
);

/// The signed-in user, or null. Null never blocks any local feature.
class AuthController extends Notifier<AuthUser?> {
  @override
  AuthUser? build() {
    final repo = ref.watch(authRepositoryProvider);
    final sub = repo.authChanges.listen(
      (user) => state = user,
      onError: (Object _, StackTrace _) => state = repo.currentUser,
    );
    ref.onDispose(sub.cancel);
    return repo.currentUser;
  }
}

final authUserProvider = NotifierProvider<AuthController, AuthUser?>(
  AuthController.new,
);

final householdInfoProvider = FutureProvider<HouseholdInfo?>((ref) async {
  final user = ref.watch(authUserProvider);
  if (user == null) return null;
  return ref.read(authRepositoryProvider).fetchHousehold();
});

final cloudCatalogProvider = Provider<CloudCatalogRepository?>((ref) => null);
final cloudHouseholdProvider = Provider<CloudHouseholdRepository?>(
  (ref) => null,
);

final cloudMembershipsProvider = FutureProvider<List<CloudHousehold>>((
  ref,
) async {
  final repo = ref.watch(cloudHouseholdProvider);
  return repo == null ? const [] : repo.memberships();
});

final cloudPrivacyRequestsProvider = FutureProvider<List<CloudPrivacyRequest>>((
  ref,
) async {
  final repo = ref.watch(cloudHouseholdProvider);
  return repo == null ? const [] : repo.privacyRequests();
});

class CloudHouseholdSelection extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String id) => state = id;
}

final cloudHouseholdSelectionProvider =
    NotifierProvider<CloudHouseholdSelection, String?>(
      CloudHouseholdSelection.new,
    );

final selectedCloudHouseholdProvider = Provider<CloudHousehold?>((ref) {
  final selected = ref.watch(cloudHouseholdSelectionProvider);
  final memberships = ref.watch(cloudMembershipsProvider).asData?.value;
  if (memberships == null || memberships.isEmpty) return null;
  for (final household in memberships) {
    if (household.id == selected) return household;
  }
  return memberships.first;
});

final recoveryRepositoryProvider = Provider<PasswordRecoveryRepository?>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  return auth is PasswordRecoveryRepository
      ? auth as PasswordRecoveryRepository
      : null;
});

final passwordRecoveryProvider = StreamProvider<bool>((ref) async* {
  final repo = ref.watch(recoveryRepositoryProvider);
  if (repo == null) return;
  yield repo.passwordRecoveryActive;
  yield* repo.passwordRecoveryChanges;
});
