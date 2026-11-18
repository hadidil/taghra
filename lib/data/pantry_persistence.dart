import 'dart:convert';

import '../domain/pantry.dart';
import '../domain/units.dart';
import 'local_store.dart';
import 'product_catalog.dart';

const kPantryKey = 'taghra.pantry.v1';

String _two(int n) => n.toString().padLeft(2, '0');

String _dateToJson(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime _dateFromJson(String s) {
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day);
}

Map<String, Object?> _toJson(PantryItem i) => {
  'productId': i.productId,
  'level': i.level.name,
  'quantity': i.quantity == null
      ? null
      : {'amount': i.quantity!.amount, 'dimension': i.quantity!.dimension.name},
  'confirmedAt': i.confirmedAt.toUtc().toIso8601String(),
  'bestBefore': i.bestBefore == null ? null : _dateToJson(i.bestBefore!),
  'source': i.source.name,
};

PantryItem _fromJson(Map<String, dynamic> j) {
  final level = StockLevel.values.byName(j['level'] as String);

  Quantity? quantity;
  final q = j['quantity'];
  if (q != null) {
    final m = Map<String, dynamic>.from(q as Map);
    final amount = m['amount'] as int;
    if (amount <= 0) throw const FormatException('Invalid pantry quantity');
    quantity = Quantity.base(
      amount,
      Dimension.values.byName(m['dimension'] as String),
    );
  }

  final best = j['bestBefore'];
  return PantryItem(
    productId: j['productId'] as String,
    level: level,
    // An "out" entry has no amount, whatever the stored data says.
    quantity: level == StockLevel.out ? null : quantity,
    confirmedAt: DateTime.parse(j['confirmedAt'] as String),
    source: PantrySource.values.byName(j['source'] as String),
    bestBefore: (best == null || level == StockLevel.out)
        ? null
        : _dateFromJson(best as String),
  );
}

/// Unreadable entries and unknown products are skipped, never fatal.
Map<String, PantryItem> loadPantry(LocalStore store) {
  final raw = store.read(kPantryKey);
  if (raw == null) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException();
    final out = <String, PantryItem>{};
    final seen = <String>{};
    final known = knownProductIds(store);
    for (final e in decoded) {
      try {
        final item = _fromJson(Map<String, dynamic>.from(e as Map));
        if (!seen.add(item.productId)) {
          out.remove(item.productId);
          store.reportCorruption(kPantryKey);
        } else if (known.contains(item.productId)) {
          out[item.productId] = item;
        } else {
          store.reportCorruption(kPantryKey);
        }
      } catch (_) {
        store.reportCorruption(kPantryKey);
      }
    }
    return out;
  } catch (_) {
    store.reportCorruption(kPantryKey);
    return {};
  }
}

String encodePantry(Map<String, PantryItem> items) =>
    jsonEncode([for (final i in items.values) _toJson(i)]);
Future<void> savePantry(LocalStore store, Map<String, PantryItem> items) {
  store.ensureWritable([kPantryKey]);
  return store.write(kPantryKey, encodePantry(items));
}
