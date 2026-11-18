import '../domain/cart_item.dart';
import '../domain/pantry.dart';
import '../domain/shopping.dart';
import 'local_store.dart';
import 'pantry_persistence.dart';
import 'persistence.dart';
import 'shopping_persistence.dart';

bool matchesTripRevision(CartItem item, TripLine line) =>
    line.cartRevision != null && item.revision == line.cartRevision;

List<PantryTransfer> previewTripPantry(
  ShoppingTrip trip,
  Map<String, PantryItem> pantry,
  DateTime now,
) => [
  for (final line in trip.lines)
    if (line.checked && line.substituteName == null && line.bought.amount > 0)
      previewPantryTransfer(
        line.productId,
        line.bought,
        pantry[line.productId],
        now,
      ),
];

/// Called by the exclusive save queue after all previous edits are acknowledged.
/// The trip ID is the idempotency key. No new purchase/stock is inferred on retry.
Future<Purchase> completePurchase(
  LocalStore store,
  ShoppingTrip approvedTrip, {
  required bool removeBoughtFromCart,
  required bool addToPantry,
  required DateTime completedAt,
  Set<String>? pantryProductIds,
}) async {
  final keys = [
    kPurchasesKey,
    kActiveTripKey,
    if (removeBoughtFromCart) kCartKey,
    if (addToPantry) kPantryKey,
  ];
  store.ensureWritable(keys);
  final history = loadPurchases(store);
  store.ensureWritable(keys);
  final id = 'trip:${approvedTrip.id}';
  for (final existing in history) {
    if (existing.id == id) return existing;
  }
  final active = loadActiveTrip(store);
  if (active == null ||
      encodeActiveTrip(active) != encodeActiveTrip(approvedTrip) ||
      active.checkedCount == 0) {
    throw const StorageFailure();
  }

  final purchase = buildPurchase(active, id: id, completedAt: completedAt);
  final changes = <String, String?>{
    kPurchasesKey: encodePurchases([...history, purchase]),
    kActiveTripKey: null,
  };
  if (removeBoughtFromCart) {
    final cart = loadCart(store);
    final remove = {
      for (final line in active.lines)
        if (line.isFullyBought) line.productId: line,
    };
    changes[kCartKey] = encodeCart([
      for (final item in cart)
        if (!remove.containsKey(item.productId) ||
            !matchesTripRevision(item, remove[item.productId]!))
          item,
    ]);
  }
  if (addToPantry) {
    final pantry = loadPantry(store);
    for (final entry in previewTripPantry(active, pantry, completedAt)) {
      if (pantryProductIds == null ||
          pantryProductIds.contains(entry.productId)) {
        pantry[entry.productId] = entry.confirm(completedAt);
      }
    }
    changes[kPantryKey] = encodePantry(pantry);
  }
  // Decoders may have detected an unreadable record. Never overwrite its bytes.
  store.ensureWritable(keys);
  await store.writeBatch(changes);
  return purchase;
}
