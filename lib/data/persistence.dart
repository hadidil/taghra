import 'dart:convert';

import '../core/money.dart';
import '../domain/cart_item.dart';
import '../domain/category.dart';
import '../domain/essential.dart';
import '../domain/pack_price.dart';
import '../domain/price_observation.dart';
import '../domain/product_preference.dart';
import '../domain/profile.dart';
import '../domain/units.dart';
import 'local_store.dart';
import 'product_catalog.dart';

// The version is part of the key so a future format change can migrate.
const kCartKey = 'taghra.cart.v1';
const kProductPrefsKey = 'taghra.productPrefs.v1';
const kCategoriesKey = 'taghra.categories.v1';
const kPricesKey = 'taghra.prices.v1';
const kCityKey = 'taghra.city.v1';
const kEssentialDecisionsKey = 'taghra.essentialDecisions.v1';

final _knownCategoryIds = {for (final c in kCategories) c.id};

Map<String, dynamic> _map(Object? v) => Map<String, dynamic>.from(v as Map);

// ---------- Quantity ----------

Map<String, Object?> _quantityToJson(Quantity q) => {
  'amount': q.amount,
  'dimension': q.dimension.name,
};

Quantity _quantityFromJson(Map<String, dynamic> j) {
  if ((j['amount'] as int) < 0) throw const FormatException();
  return Quantity.base(
    j['amount'] as int,
    Dimension.values.byName(j['dimension'] as String),
  );
}

Quantity? _optionalQuantity(Object? v) =>
    v == null ? null : _quantityFromJson(_map(v));

// ---------- Generic helpers ----------

/// Skips entries that cannot be read instead of failing the whole list.
List<T> _loadList<T>(
  LocalStore store,
  String key,
  T Function(Map<String, dynamic>) fromJson,
) {
  final raw = store.read(key);
  if (raw == null) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException();
    final out = <T>[];
    for (final entry in decoded) {
      try {
        out.add(fromJson(_map(entry)));
      } catch (_) {
        store.reportCorruption(key);
      }
    }
    return out;
  } catch (_) {
    store.reportCorruption(key);
    return [];
  }
}

Future<void> _save(LocalStore store, String key, Object value) {
  store.ensureWritable([key]);
  return store.write(key, jsonEncode(value));
}

Map<String, T> _loadEnumMap<T extends Enum>(
  LocalStore store,
  String key,
  List<T> values,
  Set<String> known,
) {
  final raw = store.read(key);
  if (raw == null) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException();
    final out = <String, T>{};
    decoded.forEach((k, v) {
      try {
        if (k is String && known.contains(k)) {
          out[k] = values.byName(v as String);
        } else {
          store.reportCorruption(key);
        }
      } catch (_) {
        store.reportCorruption(key);
      }
    });
    return out;
  } catch (_) {
    store.reportCorruption(key);
    return {};
  }
}

// ---------- Cart ----------

Map<String, Object?> _cartItemToJson(CartItem i) => {
  'productId': i.productId,
  'quantity': _quantityToJson(i.quantity),
  'rangeLow': i.rangeLow == null ? null : _quantityToJson(i.rangeLow!),
  'rangeHigh': i.rangeHigh == null ? null : _quantityToJson(i.rangeHigh!),
  'priority': i.priority.name,
  'source': i.source.name,
  'quantityEdited': i.quantityEdited,
  'revision': i.revision,
  'planningId': i.planningId,
  'notes': i.notes,
  'categoryId': i.categoryId,
  'displayUnit': i.displayUnit?.name,
  'priceQuoteKey': i.priceQuoteKey,
};

CartItem _cartItemFromJson(Map<String, dynamic> j) => CartItem(
  productId: j['productId'] as String,
  quantity: _quantityFromJson(_map(j['quantity'])),
  rangeLow: _optionalQuantity(j['rangeLow']),
  rangeHigh: _optionalQuantity(j['rangeHigh']),
  priority: ItemPriority.values.byName(j['priority'] as String),
  source: ItemSource.values.byName(j['source'] as String),
  quantityEdited: j['quantityEdited'] as bool,
  revision: j['revision'] as String?,
  planningId: j['planningId'] as String?,
  notes: j['notes'] as String? ?? '',
  categoryId: j['categoryId'] as String?,
  displayUnit: j['displayUnit'] == null
      ? null
      : Unit.values.byName(j['displayUnit'] as String),
  priceQuoteKey: j['priceQuoteKey'] as String?,
);

List<CartItem> loadCart(LocalStore store) {
  final known = knownProductIds(store);
  final seen = <String>{};
  return _loadList(store, kCartKey, _cartItemFromJson).where((i) {
    if (known.contains(i.productId) &&
        seen.add(i.productId) &&
        i.notes.length <= 500 &&
        i.quantity.amount > 0 &&
        (i.categoryId == null || _knownCategoryIds.contains(i.categoryId)) &&
        (i.displayUnit == null ||
            i.displayUnit!.dimension == i.quantity.dimension) &&
        (i.rangeLow == null || i.rangeLow!.dimension == i.quantity.dimension) &&
        (i.rangeHigh == null ||
            i.rangeHigh!.dimension == i.quantity.dimension)) {
      return true;
    }
    store.reportCorruption(kCartKey);
    return false;
  }).toList();
}

Future<void> saveCart(LocalStore store, List<CartItem> items) =>
    _save(store, kCartKey, [for (final i in items) _cartItemToJson(i)]);

// ---------- Product preferences ----------

Map<String, ProductPreference> loadProductPreferences(LocalStore store) =>
    _loadEnumMap(
      store,
      kProductPrefsKey,
      ProductPreference.values,
      knownProductIds(store),
    );

Future<void> saveProductPreferences(
  LocalStore store,
  Map<String, ProductPreference> prefs,
) => _save(store, kProductPrefsKey, {
  for (final e in prefs.entries) e.key: e.value.name,
});

// ---------- Selected categories ----------

Set<String> loadSelectedCategories(LocalStore store) {
  final raw = store.read(kCategoriesKey);
  if (raw == null) return {};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException();
    if (decoded.any((v) => v is! String || !_knownCategoryIds.contains(v))) {
      store.reportCorruption(kCategoriesKey);
    }
    return {
      for (final v in decoded)
        if (v is String && _knownCategoryIds.contains(v)) v,
    };
  } catch (_) {
    store.reportCorruption(kCategoriesKey);
    return {};
  }
}

Future<void> saveSelectedCategories(LocalStore store, Set<String> ids) =>
    _save(store, kCategoriesKey, ids.toList());

// ---------- Essentials answers ----------

Map<String, EssentialDecision> loadEssentialDecisions(LocalStore store) =>
    _loadEnumMap(
      store,
      kEssentialDecisionsKey,
      EssentialDecision.values,
      knownProductIds(store),
    );

Future<void> saveEssentialDecisions(
  LocalStore store,
  Map<String, EssentialDecision> decisions,
) => _save(store, kEssentialDecisionsKey, {
  for (final e in decisions.entries) e.key: e.value.name,
});

// ---------- Price city ----------

String? loadPriceCity(LocalStore store) {
  final city = store.read(kCityKey)?.trim();
  return (city == null || city.isEmpty) ? null : city;
}

Future<void> savePriceCity(LocalStore store, String? city) {
  store.ensureWritable([kCityKey]);
  return city == null ? store.remove(kCityKey) : store.write(kCityKey, city);
}

// ---------- Price observations ----------

Map<String, Object?> _observationToJson(PriceObservation o) => {
  'id': o.id,
  'productId': o.productId,
  'priceCentimes': o.price.price.centimes,
  'wholePacks': o.price.wholePacks,
  'packSize': _quantityToJson(o.price.packSize),
  'store': o.store,
  'city': o.city,
  'observedAt': o.observedAt.toUtc().toIso8601String(),
  'source': o.source.name,
  'verification': o.verification.name,
  'confidence': o.confidence.name,
  'observedUnit': o.observedUnit?.name,
  'shoppingSource': o.shoppingSource?.name,
};

DateTime _observationDate(String value) {
  final date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ]').firstMatch(value);
  if (date == null) throw const FormatException('Invalid observation date');
  final year = int.parse(date[1]!);
  final month = int.parse(date[2]!);
  final day = int.parse(date[3]!);
  final calendar = DateTime.utc(year, month, day);
  if (calendar.year != year || calendar.month != month || calendar.day != day) {
    throw const FormatException('Invalid observation date');
  }
  return DateTime.parse(value);
}

PriceObservation _observationFromJson(Map<String, dynamic> j) =>
    PriceObservation(
      id: j['id'] as String?,
      productId: j['productId'] as String,
      price: PackPrice(
        price: Money.centimes(j['priceCentimes'] as int),
        packSize: _quantityFromJson(_map(j['packSize'])),
        wholePacks: j['wholePacks'] as bool?,
      ),
      store: j['store'] as String,
      city: j['city'] as String,
      observedAt: _observationDate(j['observedAt'] as String),
      source: PriceSource.values.byName(j['source'] as String),
      verification: VerificationStatus.values.byName(
        j['verification'] as String,
      ),
      confidence: j['confidence'] == null
          ? null
          : PriceConfidence.values.byName(j['confidence'] as String),
      observedUnit: j['observedUnit'] == null
          ? null
          : Unit.values.byName(j['observedUnit'] as String),
      shoppingSource: j['shoppingSource'] == null
          ? null
          : ShoppingSource.values.byName(j['shoppingSource'] as String),
    );

List<PriceObservation> loadPriceObservations(LocalStore store) {
  final rows = _loadList(store, kPricesKey, _observationFromJson);
  if (rows.isEmpty) return rows;
  final known = knownProductIds(store);
  final ids = <String, int>{};
  for (final row in rows) {
    if (row.id case final id?) {
      ids.update(id, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  return rows.where((quote) {
    final id = quote.id;
    if (known.contains(quote.productId) &&
        (id == null || (id.trim().isNotEmpty && ids[id] == 1))) {
      return true;
    }
    store.reportCorruption(kPricesKey);
    return false;
  }).toList();
}

Future<void> savePriceObservations(
  LocalStore store,
  List<PriceObservation> observations,
) {
  store.ensureWritable([kPricesKey]);
  return store.write(kPricesKey, encodePriceObservations(observations));
}

String encodePriceObservations(List<PriceObservation> observations) =>
    jsonEncode([for (final o in observations) _observationToJson(o)]);

String encodeCart(List<CartItem> items) =>
    jsonEncode([for (final item in items) _cartItemToJson(item)]);
