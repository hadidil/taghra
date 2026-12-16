import '../domain/account.dart';

/// The app talks to this interface. Tests use a fake, and builds without
/// Supabase use [NoAuthRepository].
abstract class AuthRepository {
  bool get isConfigured;
  AuthUser? get currentUser;
  Stream<AuthUser?> get authChanges;

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  });

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();

  Future<HouseholdInfo?> fetchHousehold();
}

abstract interface class PasswordRecoveryRepository {
  bool get passwordRecoveryActive;
  Stream<bool> get passwordRecoveryChanges;
  Future<void> requestPasswordReset(String email);
  Future<void> completePasswordReset(String password);
}

class NoAuthRepository implements AuthRepository {
  static const _message = 'Accounts are not set up in this build.';

  @override
  bool get isConfigured => false;

  @override
  AuthUser? get currentUser => null;

  @override
  Stream<AuthUser?> get authChanges => const Stream.empty();

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) => throw const AuthFailure(_message);

  @override
  Future<void> signIn({required String email, required String password}) =>
      throw const AuthFailure(_message);

  @override
  Future<void> signOut() async {}

  @override
  Future<HouseholdInfo?> fetchHousehold() async => null;
}
