import 'dart:convert';

import '../core/money.dart';
import '../domain/budget_mode.dart';
import '../domain/shopping.dart';
import '../domain/category.dart';
import '../domain/units.dart';
import 'local_store.dart';
import 'product_catalog.dart';

const kActiveTripKey = 'taghra.activeTrip.v1';
const kPurchasesKey = 'taghra.purchases.v1';

Map<String, dynamic> _map(Object? v) => Map<String, dynamic>.from(v as Map);

Map<String, Object?> _quantityToJson(Quantity q) => {
  'amount': q.amount,
  'dimension': q.dimension.name,
};

Quantity _quantityFromJson(Object? v) {
  final j = _map(v);
  return Quantity.base(
    j['amount'] as int,
    Dimension.values.byName(j['dimension'] as String),
  );
}

Money? _moneyFromJson(Object? value) {
  if (value == null) return null;
  final money = Money.centimes(value as int);
  if (money.isNegative) throw const FormatException('Invalid spending amount');
  return money;
}

BudgetMode _modeFromJson(Object? value) => value == null
    ? BudgetMode.fixed
    : BudgetMode.values.byName(value as String);

// ---------- Active trip ----------

Map<String, Object?> _lineToJson(TripLine l) => {
  'productId': l.productId,
  'planned': _quantityToJson(l.planned),
  'cartRevision': l.cartRevision,
  'notes': l.notes,
  'categoryId': l.categoryId,
  'bought': _quantityToJson(l.bought),
  'checked': l.checked,
  'paidCentimes': l.paid?.centimes,
  'substituteName': l.substituteName,
};

TripLine _lineFromJson(Map<String, dynamic> j) {
  final planned = _quantityFromJson(j['planned']);
  final bought = _quantityFromJson(j['bought']);
  final category = j['categoryId'] as String?;
  if (planned.dimension != bought.dimension ||
      planned.amount <= 0 ||
      bought.amount <= 0 ||
      (category != null && !kCategories.any((c) => c.id == category))) {
    throw const FormatException('Invalid trip line');
  }
  return TripLine(
    productId: j['productId'] as String,
    planned: planned,
    cartRevision: j['cartRevision'] as String?,
    notes: j['notes'] as String? ?? '',
    categoryId: j['categoryId'] as String?,
    bought: bought,
    checked: j['checked'] as bool,
    paid: _moneyFromJson(j['paidCentimes']),
    substituteName: j['substituteName'] as String?,
  );
}

ShoppingTrip? loadActiveTrip(LocalStore store) {
  final raw = store.read(kActiveTripKey);
  if (raw == null) return null;
  try {
    final j = _map(jsonDecode(raw));
    final lines = <TripLine>[];
    for (final e in j['lines'] as List) {
      try {
        final line = _lineFromJson(_map(e));
        if (knownProductIds(store).contains(line.productId)) {
          lines.add(line);
        } else {
          store.reportCorruption(kActiveTripKey);
        }
      } catch (_) {
        store.reportCorruption(kActiveTripKey);
      }
    }
    if (lines.isEmpty) return null;
    return ShoppingTrip(
      id: j['id'] as String,
      startedAt: DateTime.parse(j['startedAt'] as String),
      budget: Money.centimes(j['budgetCentimes'] as int),
      budgetMode: _modeFromJson(j['budgetMode']),
      plannedCost: _moneyFromJson(j['plannedCostCentimes']),
      lines: lines,
    );
  } catch (_) {
    store.reportCorruption(kActiveTripKey);
    return null;
  }
}

String? encodeActiveTrip(ShoppingTrip? trip) => trip == null
    ? null
    : jsonEncode({
        'id': trip.id,
        'startedAt': trip.startedAt.toUtc().toIso8601String(),
        'budgetCentimes': trip.budget.centimes,
        'budgetMode': trip.budgetMode.name,
        'plannedCostCentimes': trip.plannedCost?.centimes,
        'lines': [for (final l in trip.lines) _lineToJson(l)],
      });
Future<void> saveActiveTrip(LocalStore store, ShoppingTrip? trip) {
  store.ensureWritable([kActiveTripKey]);
  final raw = encodeActiveTrip(trip);
  return raw == null
      ? store.remove(kActiveTripKey)
      : store.write(kActiveTripKey, raw);
}

// ---------- Purchase history ----------

Map<String, Object?> _itemToJson(PurchaseItem i) => {
  'productId': i.productId,
  'notes': i.notes,
  'categoryId': i.categoryId,
  'planned': _quantityToJson(i.planned),
  'bought': _quantityToJson(i.bought),
  'paidCentimes': i.paid?.centimes,
  'substituteName': i.substituteName,
};

PurchaseItem _itemFromJson(Map<String, dynamic> j) => PurchaseItem(
  productId: j['productId'] as String,
  notes: j['notes'] as String? ?? '',
  categoryId: j['categoryId'] as String?,
  planned: _quantityFromJson(j['planned']),
  bought: _quantityFromJson(j['bought']),
  paid: _moneyFromJson(j['paidCentimes']),
  substituteName: j['substituteName'] as String?,
);

Map<String, Object?> _purchaseToJson(Purchase p) => {
  'id': p.id,
  'startedAt': p.startedAt.toUtc().toIso8601String(),
  'completedAt': p.completedAt.toUtc().toIso8601String(),
  'budgetCentimes': p.budget.centimes,
  'budgetMode': p.budgetMode.name,
  'plannedCostCentimes': p.plannedCost?.centimes,
  'items': [for (final i in p.items) _itemToJson(i)],
  'notBought': p.notBoughtProductIds,
};

Purchase _purchaseFromJson(Map<String, dynamic> j) => Purchase(
  id: j['id'] as String,
  startedAt: DateTime.parse(j['startedAt'] as String),
  completedAt: DateTime.parse(j['completedAt'] as String),
  budget: Money.centimes(j['budgetCentimes'] as int),
  budgetMode: _modeFromJson(j['budgetMode']),
  plannedCost: _moneyFromJson(j['plannedCostCentimes']),
  items: [for (final e in j['items'] as List) _itemFromJson(_map(e))],
  notBoughtProductIds: [for (final e in j['notBought'] as List) e as String],
);

/// A record that cannot be read completely is skipped as a whole.
/// Records are kept even if a product later leaves the catalog.
List<Purchase> loadPurchases(LocalStore store) {
  final raw = store.read(kPurchasesKey);
  if (raw == null) return [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException();
    final out = <Purchase>[];
    for (final e in decoded) {
      try {
        out.add(_purchaseFromJson(_map(e)));
      } catch (_) {
        store.reportCorruption(kPurchasesKey);
      }
    }
    return out;
  } catch (_) {
    store.reportCorruption(kPurchasesKey);
    return [];
  }
}

String encodePurchases(List<Purchase> purchases) =>
    jsonEncode([for (final p in purchases) _purchaseToJson(p)]);
Future<void> savePurchases(LocalStore store, List<Purchase> purchases) {
  store.ensureWritable([kPurchasesKey]);
  return store.write(kPurchasesKey, encodePurchases(purchases));
}
