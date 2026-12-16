import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/auth_repository.dart';
import '../data/cloud_grocery_repository.dart';
import '../data/device_workspace_repository.dart';
import '../data/local_store.dart';
import '../features/account/account_providers.dart';
import 'router.dart';

/// Remounts providers, navigation stacks and in-progress forms on account
/// changes. Rendering the prior workspace while the next opens is unsafe.
class DeviceWorkspace extends StatefulWidget {
  const DeviceWorkspace({
    super.key,
    required this.auth,
    required this.stores,
    required this.app,
    this.catalog,
    this.householdFor,
  });

  final AuthRepository auth;
  final DeviceWorkspaceRepository stores;
  final Widget Function(GoRouter router) app;
  final CloudCatalogRepository? catalog;
  final CloudHouseholdRepository Function(String accountId)? householdFor;

  @override
  State<DeviceWorkspace> createState() => _DeviceWorkspaceState();
}

class _DeviceWorkspaceState extends State<DeviceWorkspace> {
  late final StreamSubscription<dynamic> _authChanges;
  late Future<LocalStore> _opening;
  String? _accountId;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _accountId = widget.auth.currentUser?.id;
    _opening = widget.stores.open(accountId: _accountId);
    _authChanges = widget.auth.authChanges.listen(
      (_) => _checkAccount(),
      onError: (Object _, StackTrace _) => _checkAccount(),
    );
  }

  void _checkAccount() {
    final id = widget.auth.currentUser?.id;
    if (!mounted || id == _accountId) return;
    setState(() {
      _accountId = id;
      _generation++;
      _opening = widget.stores.open(accountId: id);
    });
  }

  @override
  void dispose() {
    unawaited(_authChanges.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LocalStore>(
      future: _opening,
      builder: (context, snapshot) {
        final store = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        if (store == null) {
          return MaterialApp(
            home: Scaffold(
              body: Center(
                child: snapshot.hasError
                    ? TextButton(
                        onPressed: () => setState(() {
                          _opening = widget.stores.open(accountId: _accountId);
                        }),
                        child: const Text(
                          'Retry opening this device workspace',
                        ),
                      )
                    : const CircularProgressIndicator(
                        semanticsLabel: 'Opening device workspace',
                      ),
              ),
            ),
          );
        }
        final id = _accountId;
        return ProviderScope(
          key: ValueKey(_generation),
          overrides: [
            localStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(widget.auth),
            cloudCatalogProvider.overrideWithValue(widget.catalog),
            cloudHouseholdProvider.overrideWithValue(
              id == null ? null : widget.householdFor?.call(id),
            ),
          ],
          child: _WorkspaceNavigation(
            auth: widget.auth,
            fromAccountChange: _generation != 0,
            app: widget.app,
          ),
        );
      },
    );
  }
}

class _WorkspaceNavigation extends StatefulWidget {
  const _WorkspaceNavigation({
    required this.auth,
    required this.fromAccountChange,
    required this.app,
  });

  final AuthRepository auth;
  final bool fromAccountChange;
  final Widget Function(GoRouter router) app;

  @override
  State<_WorkspaceNavigation> createState() => _WorkspaceNavigationState();
}

class _WorkspaceNavigationState extends State<_WorkspaceNavigation> {
  late final GoRouter _router;
  StreamSubscription<bool>? _recovery;

  @override
  void initState() {
    super.initState();
    final auth = widget.auth;
    final recovery = auth is PasswordRecoveryRepository
        ? auth as PasswordRecoveryRepository
        : null;
    final showAccount =
        widget.fromAccountChange || (recovery?.passwordRecoveryActive ?? false);
    _router = createAppRouter(
      initialLocation: showAccount ? '/profile/account' : '/home',
    );
    _recovery = recovery?.passwordRecoveryChanges.listen((active) {
      if (active && mounted) _router.go('/profile/account');
    });
  }

  @override
  void dispose() {
    unawaited(_recovery?.cancel());
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.app(_router);
}
