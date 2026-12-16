String? validateEmail(String value) {
  final s = value.trim();
  if (s.isEmpty) return 'Enter your email.';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validateNewPassword(String value) {
  if (value.length < 8) return 'Use at least 8 characters.';
  return null;
}
