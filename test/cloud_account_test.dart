import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;
import 'package:taghra/data/auth_repository.dart';
import 'package:taghra/data/cloud_grocery_repository.dart';
import 'package:taghra/data/supabase_grocery_repository.dart';
import 'package:taghra/domain/account.dart';
import 'package:taghra/features/account/account_providers.dart';
import 'package:taghra/features/account/account_screen.dart';
import 'package:taghra/features/account/cloud_account_panel.dart';

const _publishable = 'sb_publishable_fixture';
const _first = '10000000-0000-4000-8000-000000000001';
const _second = '10000000-0000-4000-8000-000000000002';

void main() {
  test('typed account queries pin the bearer and discard a switched account response', () {
    return HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        _publishable,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      final firstToken = await _setSession(client, _first);
      final repository = SupabaseHouseholdRepository(
        client,
        _publishable,
        accountId: _first,
      );
      final requests = StreamIterator(server);
      addTearDown(requests.cancel);

      final membership = repository.memberships();
      expect(await requests.moveNext(), isTrue);
      final lookup = requests.current;
      expect(lookup.uri.path, '/rest/v1/household_members');
      expect(lookup.uri.queryParameters['user_id'], 'eq.$_first');
      expect(lookup.headers.value('apikey'), _publishable);
      expect(
        lookup.headers.value(HttpHeaders.authorizationHeader),
        'Bearer $firstToken',
      );
      _json(lookup.response, [
        {
          'household_id': 'household-a',
          'role': 'owner',
          'households': {'name': 'Household A'},
        },
      ]);
      expect(await membership, [
        (id: 'household-a', name: 'Household A', role: 'owner'),
      ]);

      final queue = repository.queuePrivacyRequest(PrivacyRequestKind.export);
      final failed = expectLater(queue, throwsA(isA<CloudFailure>()));
      expect(await requests.moveNext(), isTrue);
      final submission = requests.current;
      expect(submission.method, 'POST');
      expect(submission.uri.path, '/rest/v1/privacy_requests');
      expect(
        submission.headers.value(HttpHeaders.authorizationHeader),
        'Bearer $firstToken',
      );
      expect(jsonDecode(await utf8.decoder.bind(submission).join()), {
        'request_kind': 'export',
      });
      await _setSession(client, _second);
      submission.response.statusCode = HttpStatus.created;
      await submission.response.close();
      await failed;
      await expectLater(repository.memberships(), throwsA(isA<CloudFailure>()));
    }, _LoopbackHttpOverrides());
  });

  testWidgets(
    'household selection is explicit and a canceled privacy action sends nothing',
    (tester) async {
      final cloud = _Cloud();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cloudHouseholdProvider.overrideWithValue(cloud)],
          child: const MaterialApp(home: Scaffold(body: CloudAccountPanel())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('First (owner)'), findsOneWidget);
      await tester.tap(find.byTooltip('Select cloud household'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second (member)'));
      await tester.pumpAndSettle();
      expect(find.text('Second (member)'), findsOneWidget);

      await tester.tap(find.text('Request account deletion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(cloud.queued, isEmpty);

      await tester.tap(find.text('Request data export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Queue request'));
      await tester.pumpAndSettle();
      expect(cloud.queued, [PrivacyRequestKind.export]);
      expect(find.text('Request queued for review.'), findsOneWidget);
      expect(find.textContaining('Data export · Queued'), findsOneWidget);
    },
  );

  testWidgets(
    'recovery prompts for an address and updates only from recovery state',
    (tester) async {
      final auth = _RecoverableAuth();
      addTearDown(auth.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(auth)],
          child: const MaterialApp(home: AccountScreen()),
        ),
      );
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(auth.requested, isNull);
      await tester.enterText(
        find.byType(TextField).first,
        'recovery@example.test',
      );
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(auth.requested, 'recovery@example.test');
      expect(
        find.textContaining('If the address can receive a reset link'),
        findsOneWidget,
      );

      auth.openLink();
      await tester.pumpAndSettle();
      expect(find.text('Reset password'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'short');
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(auth.updated, isFalse);
      await tester.enterText(find.byType(TextField), 'fixture-long-password');
      await tester.tap(find.text('Update password'));
      await tester.pumpAndSettle();
      expect(auth.updated, isTrue);
      expect(find.text('Signed in'), findsOneWidget);
    },
  );
}

class _LoopbackHttpOverrides extends HttpOverrides {}

Future<String> _setSession(SupabaseClient client, String accountId) async {
  String encoded(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final expiration = DateTime.now().add(const Duration(hours: 1));
  final token =
      '${encoded({'alg': 'HS256'})}.'
      '${encoded({'sub': accountId, 'exp': expiration.millisecondsSinceEpoch ~/ 1000})}.fixture';
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': token,
      'refresh_token': 'fixture-refresh',
      'token_type': 'bearer',
      'user': {
        'id': accountId,
        'aud': 'authenticated',
        'created_at': '2025-01-01',
      },
    }),
  );
  return token;
}

void _json(HttpResponse response, Object value) {
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(value));
  unawaited(response.close());
}

class _Cloud implements CloudHouseholdRepository {
  final queued = <PrivacyRequestKind>[];

  @override
  Future<List<CloudHousehold>> memberships() async => [
    (id: 'a', name: 'First', role: 'owner'),
    (id: 'b', name: 'Second', role: 'member'),
  ];

  @override
  Future<void> queuePrivacyRequest(PrivacyRequestKind kind) async {
    queued.add(kind);
  }

  @override
  Future<List<CloudPrivacyRequest>> privacyRequests() async => [
    for (final kind in queued)
      (
        kind: kind,
        status: PrivacyRequestStatus.queued,
        requestedAt: DateTime(2025),
      ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecoverableAuth extends NoAuthRepository
    implements PasswordRecoveryRepository {
  final _auth = StreamController<AuthUser?>.broadcast();
  final _recovery = StreamController<bool>.broadcast();
  AuthUser? _user;
  bool _recovering = false;
  String? requested;
  bool updated = false;

  @override
  bool get isConfigured => true;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get authChanges => _auth.stream;

  @override
  bool get passwordRecoveryActive => _recovering;

  @override
  Stream<bool> get passwordRecoveryChanges => _recovery.stream;

  @override
  Future<void> requestPasswordReset(String email) async => requested = email;

  @override
  Future<void> completePasswordReset(String password) async {
    updated = true;
    _recovering = false;
    _recovery.add(false);
  }

  void openLink() {
    _user = const AuthUser(id: _first, email: 'recovery@example.test');
    _recovering = true;
    _auth.add(_user);
    _recovery.add(true);
  }

  Future<void> close() async {
    await _auth.close();
    await _recovery.close();
  }
}
