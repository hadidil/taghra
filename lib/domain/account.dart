class AuthUser {
  const AuthUser({required this.id, required this.email});

  final String id;
  final String? email;
}

enum SignUpOutcome { signedIn, confirmationRequired }

/// A problem the person can read. Never contains secrets.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class HouseholdInfo {
  const HouseholdInfo({
    required this.name,
    required this.memberCount,
    required this.role,
  });

  final String name;
  final int memberCount;

  /// 'owner' or 'member'.
  final String role;
}
