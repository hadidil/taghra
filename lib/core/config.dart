import 'dart:convert';

/// Values come from `--dart-define-from-file=env.json`. If they are missing,
/// the app runs normally without accounts.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get hasSupabase => acceptsSupabase(supabaseUrl, supabaseKey);

  static const recoveryRedirect = 'com.taghra.taghra://auth-callback/';

  static bool acceptsRecoveryCallback(Uri uri) {
    final codes = uri.queryParametersAll['code'];
    return uri.scheme == 'com.taghra.taghra' &&
        uri.host == 'auth-callback' &&
        uri.path == '/' &&
        uri.userInfo.isEmpty &&
        !uri.hasPort &&
        !uri.hasFragment &&
        codes != null &&
        codes.length == 1 &&
        codes.single.isNotEmpty;
  }

  static bool acceptsSupabase(String url, String key) {
    final endpoint = Uri.tryParse(url);
    if (endpoint == null ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        (endpoint.path.isNotEmpty && endpoint.path != '/')) {
      return false;
    }
    final loopback = const ['localhost', '127.0.0.1', '::1'];
    if (endpoint.scheme != 'https' &&
        !(endpoint.scheme == 'http' && loopback.contains(endpoint.host))) {
      return false;
    }
    if (RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(key)) return true;
    final parts = key.split('.');
    if (parts.length != 3 || parts.any((part) => part.isEmpty)) return false;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } on FormatException {
      return false;
    }
  }
}
