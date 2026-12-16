import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/account.dart';
import '../../domain/auth_validation.dart';
import 'account_providers.dart';
import 'cloud_account_panel.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(authRepositoryProvider);
    final user = ref.watch(authUserProvider);
    final recovering =
        ref.watch(passwordRecoveryProvider).asData?.value ??
        ref.watch(recoveryRepositoryProvider)?.passwordRecoveryActive ??
        false;

    return Scaffold(
      appBar: AppBar(title: const Text('Your account')),
      body: !repo.isConfigured
          ? const _NotConfigured()
          : recovering && user != null
          ? const _RecoverPasswordForm()
          : user == null
          ? const _SignInForm()
          : const _SignedIn(),
    );
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Text(
        'Accounts are not set up in this build, so Taghra works on this '
        'device only. Everything else works as usual.\n\n'
        'To enable accounts, run the app with '
        '--dart-define-from-file=env.json.',
      ),
    );
  }
}

class _SignInForm extends ConsumerStatefulWidget {
  const _SignInForm();

  @override
  ConsumerState<_SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends ConsumerState<_SignInForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final emailError = validateEmail(_email.text);
    final passwordError = _creating
        ? validateNewPassword(_password.text)
        : (_password.text.isEmpty ? 'Enter your password.' : null);
    if (emailError != null || passwordError != null) {
      setState(() {
        _error = emailError ?? passwordError;
        _info = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });

    final repo = ref.read(authRepositoryProvider);
    try {
      if (_creating) {
        final outcome = await repo.signUp(
          email: _email.text,
          password: _password.text,
        );
        if (mounted && outcome == SignUpOutcome.confirmationRequired) {
          setState(
            () => _info =
                'Check your email to confirm your account, then sign in.',
          );
        }
      } else {
        await repo.signIn(email: _email.text, password: _password.text);
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestReset() async {
    final error = validateEmail(_email.text);
    final recovery = ref.read(recoveryRepositoryProvider);
    if (recovery == null) return;
    setState(() {
      _info = null;
      _error = error;
      _busy = error == null;
    });
    if (error != null) return;
    try {
      await recovery.requestPasswordReset(_email.text);
      if (mounted) {
        setState(
          () => _info =
              'If the address can receive a reset link, check your email and '
              'open the latest link on this device.',
        );
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final recovery = ref.watch(recoveryRepositoryProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          _creating ? 'Create an account' : 'Sign in',
          style: textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'An account is optional. Guest groceries stay in the guest '
          'workspace on this device. Sign out to return to them.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(
            labelText: 'Email',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: [
            _creating ? AutofillHints.newPassword : AutofillHints.password,
          ],
          decoration: InputDecoration(
            labelText: 'Password',
            helperText: _creating ? 'At least 8 characters.' : null,
            border: const OutlineInputBorder(),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_info != null)
          Padding(padding: const EdgeInsets.only(top: 12), child: Text(_info!)),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_creating ? 'Create account' : 'Sign in'),
          ),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _creating = !_creating;
                  _error = null;
                  _info = null;
                }),
          child: Text(
            _creating ? 'I already have an account' : 'Create a new account',
          ),
        ),
        if (!_creating && recovery != null)
          TextButton(
            onPressed: _busy ? null : _requestReset,
            child: const Text('Forgot password?'),
          ),
      ],
    );
  }
}

class _RecoverPasswordForm extends ConsumerStatefulWidget {
  const _RecoverPasswordForm();

  @override
  ConsumerState<_RecoverPasswordForm> createState() =>
      _RecoverPasswordFormState();
}

class _RecoverPasswordFormState extends ConsumerState<_RecoverPasswordForm> {
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = validateNewPassword(_password.text);
    final recovery = ref.read(recoveryRepositoryProvider);
    if (recovery == null) return;
    setState(() {
      _error = error;
      _busy = error == null;
    });
    if (error != null) return;
    try {
      await recovery.completePasswordReset(_password.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Password updated.')));
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text('Reset password', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        decoration: InputDecoration(
          labelText: 'New password',
          errorText: _error,
          helperText: 'At least 8 characters.',
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: const Text('Update password'),
      ),
      OutlinedButton(
        onPressed: _busy ? null : () => _signOut(context, ref),
        child: const Text('Cancel and sign out'),
      ),
    ],
  );
}

Future<void> _signOut(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(authRepositoryProvider).signOut();
  } on AuthFailure catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class _SignedIn extends ConsumerWidget {
  const _SignedIn();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authUserProvider);
    if (user == null) return const SizedBox.shrink();
    final cloud = ref.watch(cloudHouseholdProvider);
    final household = cloud == null ? ref.watch(householdInfoProvider) : null;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Signed in', style: textTheme.titleMedium),
        Text(user.email ?? 'No email on this account'),
        const SizedBox(height: 16),
        if (cloud != null) const CloudAccountPanel(),
        if (household != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your household', style: textTheme.titleMedium),
                  const SizedBox(height: 8),
                  household.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Could not load your household. Check your '
                          'connection and try again.',
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(householdInfoProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                    data: (h) => Text(
                      h == null
                          ? 'No household found for this account.'
                          : '${h.name} · ${h.memberCount} '
                                '${h.memberCount == 1 ? 'member' : 'members'} · '
                                'you are the ${h.role}',
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Grocery data for this account stays on this device in its own '
          'workspace. Signing out returns you to your guest groceries.',
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => _signOut(context, ref),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
