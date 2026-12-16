import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../core/config.dart';
import '../domain/account.dart';
import 'auth_repository.dart';

class SupabaseAuthRepository
    implements AuthRepository, PasswordRecoveryRepository {
  SupabaseAuthRepository(this._client) {
    _client.auth.onAuthStateChange.listen(_trackRecovery, onError: _authError);
  }

  final SupabaseClient _client;
  final _recovery = StreamController<bool>.broadcast();
  String? _recoveryUser;

  static const _network =
      'Could not reach the server. Check your connection and try again.';

  AuthUser? _map(User? user) => user == null || user.isAnonymous
      ? null
      : AuthUser(id: user.id, email: user.email);

  @override
  bool get isConfigured => true;

  @override
  AuthUser? get currentUser => _map(_client.auth.currentUser);

  @override
  Stream<AuthUser?> get authChanges => _client.auth.onAuthStateChange
      .handleError(_authError)
      .map((_) => currentUser);

  @override
  bool get passwordRecoveryActive =>
      _recoveryUser != null && _recoveryUser == currentUser?.id;

  @override
  Stream<bool> get passwordRecoveryChanges => _recovery.stream;

  void _trackRecovery(AuthState state) {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      _setRecovery(_map(state.session?.user)?.id);
    } else if (state.event == AuthChangeEvent.signedOut ||
        _recoveryUser != state.session?.user.id) {
      _setRecovery(null);
    }
  }

  void _setRecovery(String? id) {
    if (_recoveryUser == id) return;
    _recoveryUser = id;
    _recovery.add(passwordRecoveryActive);
  }

  void _authError(Object error, StackTrace stackTrace) {
    if (currentUser == null) _setRecovery(null);
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    if (currentUser != null) {
      throw const AuthFailure('Sign out to request a password reset.');
    }
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: AppConfig.recoveryRedirect,
      );
    } on AuthException {
      // Keep the same response for all addresses, including unregistered ones.
    } catch (_) {
      throw const AuthFailure(_network);
    }
  }

  @override
  Future<void> completePasswordReset(String password) async {
    if (!passwordRecoveryActive) {
      throw const AuthFailure('Open a new password reset link to continue.');
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      _setRecovery(null);
    } on AuthException {
      throw const AuthFailure(
        'Could not update your password. Try another password or request a new link.',
      );
    } catch (_) {
      throw const AuthFailure(_network);
    }
  }

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _client.auth.signUp(
        email: email.trim(),
        password: password,
      );
      return res.session == null
          ? SignUpOutcome.confirmationRequired
          : SignUpOutcome.signedIn;
    } on AuthException {
      throw const AuthFailure(
        'Could not create your account. Check the details or try signing in.',
      );
    } catch (_) {
      throw const AuthFailure(_network);
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException {
      throw const AuthFailure(
        'Could not sign in. Check your credentials and email confirmation.',
      );
    } catch (_) {
      throw const AuthFailure(_network);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException {
      throw const AuthFailure('Could not finish signing out. Try again.');
    } catch (_) {
      throw const AuthFailure(_network);
    }
  }

  @override
  Future<HouseholdInfo?> fetchHousehold() async {
    final user = currentUser;
    if (user == null) return null;

    final mine = await _client
        .from('household_members')
        .select('household_id, role, households(name)')
        .eq('user_id', user.id)
        .limit(1)
        .maybeSingle();
    if (mine == null) return null;

    final householdId = mine['household_id'] as String;
    final members = await _client
        .from('household_members')
        .select('user_id')
        .eq('household_id', householdId);

    final household = mine['households'];
    final name = household is Map ? household['name'] as String? : null;

    return HouseholdInfo(
      name: name ?? 'My household',
      memberCount: members.length,
      role: mine['role'] as String,
    );
  }
}
