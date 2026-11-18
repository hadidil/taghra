import 'units.dart';

enum ProductForm { generic, loose, sealedPack }

class Product {
  const Product({
    required this.id,
    required this.categoryId,
    required this.name,
    this.aliases = const [],
    this.defaultUnit = Unit.each,
    this.form = ProductForm.generic,
    this.packContents,
    this.genericProductId,
    this.isCustom = false,
    this.isUnavailable = false,
  });

  final String id;
  final String categoryId;
  final String name;
  final List<String> aliases;
  final Unit defaultUnit;
  final ProductForm form;

  /// Known contents of ONE sealed pack, entered by the user. Null is unknown.
  final Quantity? packContents;
  final String? genericProductId;
  final bool isCustom;

  /// Display-only fallback for unavailable catalog references, never purchasable.
  final bool isUnavailable;
  Dimension get dimension => defaultUnit.dimension;
  String get canonicalId => genericProductId ?? id;
  List<Unit> get units =>
      Unit.values.where((u) => u.dimension == dimension).toList();
  bool accepts(Quantity quantity) =>
      !isUnavailable && quantity.dimension == dimension && quantity.amount > 0;

  void validate() {
    if (id.trim().isEmpty ||
        name.trim().isEmpty ||
        name.length > 160 ||
        genericProductId == id ||
        (form == ProductForm.sealedPack) != (defaultUnit == Unit.pack) ||
        (packContents != null &&
            (form != ProductForm.sealedPack ||
                packContents!.amount <= 0 ||
                packContents!.dimension == Dimension.pack))) {
      throw const FormatException('Invalid product details');
    }
  }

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
