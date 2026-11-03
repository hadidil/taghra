class Product {
  const Product({
    required this.id,
    required this.categoryId,
    required this.name,
    this.aliases = const [],
  });

  final String id;
  final String categoryId;
  final String name;
  final List<String> aliases;

  /// True if [query] matches the name or any alias (accents ignored).
  bool matches(String query) {
    final q = normalizeText(query);
    if (q.isEmpty) return true;
    return [name, ...aliases].any((s) => normalizeText(s).contains(q));
  }
}

/// Lowercases, removes French accents and Arabic diacritics,
/// and unifies Arabic alef variants so searches match loosely.
String normalizeText(String input) {
  const map = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'ö': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'أ': 'ا',
    'إ': 'ا',
    'آ': 'ا',
  };
  final buf = StringBuffer();
  for (final rune in input.trim().toLowerCase().runes) {
    if (rune >= 0x064B && rune <= 0x065F) continue; // Arabic diacritics
    final ch = String.fromCharCode(rune);
    buf.write(map[ch] ?? ch);
  }
  return buf.toString();
}
