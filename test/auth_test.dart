import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taghra/data/auth_repository.dart';
import 'package:taghra/domain/account.dart';
import 'package:taghra/domain/auth_validation.dart';
import 'package:taghra/features/account/account_providers.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.user, this.household});

  AuthUser? user;
  HouseholdInfo? household;
  bool needsConfirmation = false;
  final _changes = StreamController<AuthUser?>.broadcast();

  @override
  bool get isConfigured => true;

  @override
  AuthUser? get currentUser => user;

  @override
  Stream<AuthUser?> get authChanges => _changes.stream;

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
  }) async {
    if (needsConfirmation) return SignUpOutcome.confirmationRequired;
    user = AuthUser(id: 'u1', email: email);
    _changes.add(user);
    return SignUpOutcome.signedIn;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (password != 'correct-password') {
      throw const AuthFailure('Invalid login credentials');
    }
    user = AuthUser(id: 'u1', email: email);
    _changes.add(user);
  }

  @override
  Future<void> signOut() async {
    user = null;
    _changes.add(null);
  }

  @override
  Future<HouseholdInfo?> fetchHousehold() async => household;
}

ProviderContainer openApp(AuthRepository repo) {
  final container = ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('validation', () {
    test('email', () {
      expect(validateEmail(''), isNotNull);
      expect(validateEmail('   '), isNotNull);
      expect(validateEmail('nobody'), isNotNull);
      expect(validateEmail('a@b'), isNotNull);
      expect(validateEmail('a b@c.com'), isNotNull);
      expect(validateEmail('amina@example.com'), isNull);
      expect(validateEmail('  amina@example.com  '), isNull);
    });

    test('new password needs at least 8 characters', () {
      expect(validateNewPassword('short'), isNotNull);
      expect(validateNewPassword('1234567'), isNotNull);
      expect(validateNewPassword('12345678'), isNull);
    });
  });

  group('without accounts configured', () {
    test('the app is signed out and sign-in explains why it cannot work', () {
      final repo = NoAuthRepository();
      expect(repo.isConfigured, isFalse);
      expect(repo.currentUser, isNull);
      expect(
        () => repo.signIn(email: 'a@b.com', password: 'x'),
        throwsA(isA<AuthFailure>()),
      );
      expect(
        () => repo.signUp(email: 'a@b.com', password: 'x'),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('the default provider means no user and no household', () async {
      final app = ProviderContainer();
      addTearDown(app.dispose);
      expect(app.read(authUserProvider), isNull);
      expect(await app.read(householdInfoProvider.future), isNull);
    });
  });

  group('with accounts', () {
    test('starts with the stored session', () {
      final app = openApp(
        FakeAuthRepository(
          user: const AuthUser(id: 'u1', email: 'a@b.com'),
        ),
      );
      expect(app.read(authUserProvider)!.email, 'a@b.com');
    });

    test('signing in and out follows the repository', () async {
      final repo = FakeAuthRepository();
      final app = openApp(repo);
      expect(app.read(authUserProvider), isNull);

      await repo.signIn(email: 'a@b.com', password: 'correct-password');
      await settle();
      expect(app.read(authUserProvider)!.id, 'u1');

      await repo.signOut();
      await settle();
      expect(app.read(authUserProvider), isNull);
    });

    test('a wrong password changes nothing', () async {
      final repo = FakeAuthRepository();
      final app = openApp(repo);

      await expectLater(
        repo.signIn(email: 'a@b.com', password: 'nope'),
        throwsA(isA<AuthFailure>()),
      );
      await settle();
      expect(app.read(authUserProvider), isNull);
    });

    test('sign-up that needs confirmation does not sign anyone in', () async {
      final repo = FakeAuthRepository()..needsConfirmation = true;
      final app = openApp(repo);

      final outcome = await repo.signUp(
        email: 'a@b.com',
        password: 'long-enough-password',
      );
      await settle();
      expect(outcome, SignUpOutcome.confirmationRequired);
      expect(app.read(authUserProvider), isNull);
    });

    test('the household is only loaded when signed in', () async {
      const info = HouseholdInfo(
        name: 'My household',
        memberCount: 1,
        role: 'owner',
      );
      final repo = FakeAuthRepository(household: info);
      final app = openApp(repo);

      expect(await app.read(householdInfoProvider.future), isNull);

      await repo.signIn(email: 'a@b.com', password: 'correct-password');
      await settle();
      final loaded = await app.read(householdInfoProvider.future);
      expect(loaded!.name, 'My household');
      expect(loaded.memberCount, 1);
      expect(loaded.role, 'owner');

      await repo.signOut();
      await settle();
      expect(await app.read(householdInfoProvider.future), isNull);
    });
  });
}
