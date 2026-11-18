import 'cart_item.dart';
import 'essential.dart';
import 'pantry.dart';
import 'product.dart';
import 'product_preference.dart';
import 'profile.dart';
import 'quantity_engine.dart';
import 'shopping.dart';
import 'units.dart';

typedef GroceryPlanRequest = ({bool selectionOnly, String? purchaseId});

class GrocerySuggestion {
  const GrocerySuggestion({
    required this.product,
    required this.explicitlySelected,
    required this.source,
    required this.quantity,
    required this.estimate,
    required this.stockUse,
    required this.adjustment,
    required this.restrictionMatch,
    required this.avoided,
    this.stock,
  });

  final Product product;
  final bool explicitlySelected;
  final String source;
  final Quantity? quantity;
  final QuantityEstimate? estimate;
  final PantryUse stockUse;
  final PantryAdjustment? adjustment;
  final PantryItem? stock;
  final bool restrictionMatch;
  final bool avoided;

  bool get includedByDefault =>
      quantity != null &&
      !restrictionMatch &&
      !avoided &&
      adjustment?.coversEstimate != true;

  bool get usedPantry =>
      adjustment != null &&
      !adjustment!.coversEstimate &&
      quantity != null &&
      quantity != (estimate?.low ?? adjustment!.netLow + adjustment!.stock);

  Object get evidence => (
    product.id,
    product.dimension,
    product.form,
    product.packContents,
    source,
    quantity,
    estimate?.low,
    estimate?.high,
    estimate?.confidence,
    estimate?.explanation,
    stockUse,
    stock?.quantity,
    stock?.confirmedAt,
    stock?.bestBefore,
    adjustment?.netLow,
    adjustment?.netHigh,
    restrictionMatch,
    avoided,
  );

  CartItem cartDraft(
    Quantity amount, {
    required Unit unit,
    required bool manuallySet,
  }) => CartItem(
    productId: product.id,
    quantity: amount,
    quantityEdited: manuallySet || usedPantry,
    rangeLow: estimate?.low,
    rangeHigh: estimate?.high,
    displayUnit: unit,
    source: ItemSource.groceryPlan,
  );
}

class _ReceiptLine {
  const _ReceiptLine(this.tripId, this.date, this.line);

  final String tripId;
  final DateTime date;
  final PurchaseItem line;
}

List<GrocerySuggestion> proposeGroceries({
  required Iterable<Product> catalog,
  required HouseholdProfile profile,
  required Set<String> selectedIds,
  required Map<String, ProductPreference> preferences,
  required List<CartItem> cart,
  required List<Purchase> purchases,
  required Map<String, PantryItem> pantry,
  required Iterable<EssentialRule> essentialRules,
  required QuantityEstimate? Function(String productId) estimateFor,
  required GroceryPlanRequest request,
  required DateTime now,
}) {
  final products = {for (final p in catalog) p.id: p};
  final existingIds = {for (final line in cart) line.productId};
  final coveredFamilies = {
    for (final id in {
      ...existingIds,
      if (request.purchaseId == null) ...selectedIds,
    })
      products[id]?.canonicalId ?? id,
  };
  final occasional = {
    for (final rule in essentialRules)
      if (rule.kind == EssentialKind.occasionalPantry ||
          rule.kind == EssentialKind.householdMaintenance)
        rule.productId,
  };
  final recent = <String, List<_ReceiptLine>>{};
  if (!request.selectionOnly) {
    for (final purchase in purchases) {
      final date = purchase.completedAt;
      if (date.isAfter(now) || date.isBefore(purchase.startedAt)) continue;
      if (request.purchaseId != null) {
        if (purchase.id != request.purchaseId) continue;
      } else if (now.difference(date) > const Duration(days: 90)) {
        continue;
      }
      for (final line in purchase.items) {
        if (line.substituteName != null ||
            products[line.productId]?.accepts(line.bought) != true) {
          continue;
        }
        recent
            .putIfAbsent(line.productId, () => [])
            .add(_ReceiptLine(purchase.id, date, line));
      }
    }
  }

  final suggestions = <GrocerySuggestion>[];
  for (final product in products.values) {
    final id = product.id;
    if (existingIds.contains(id) || product.isUnavailable) continue;
    final explicit = selectedIds.contains(id) && request.purchaseId == null;
    final pref = preferences[id] ?? preferences[product.genericProductId];
    final avoided = pref == ProductPreference.avoid;
    final restrictionMatch = profile.hasRestrictionMatch(product);
    final received = recent[id] ?? const [];
    final frequency = received.map((entry) => entry.tripId).toSet().length;
    final regularly = pref == ProductPreference.buyRegularly;
    final repeatTrip = request.purchaseId != null && frequency > 0;

    if (!explicit) {
      if (request.selectionOnly ||
          coveredFamilies.contains(product.canonicalId) ||
          {
            product.categoryId,
            products[product.canonicalId]?.categoryId,
          }.any((category) => category == 'household' || category == 'other') ||
          occasional.contains(product.canonicalId) ||
          pref == ProductPreference.buyOccasionally ||
          pref == ProductPreference.alreadyHave ||
          avoided ||
          restrictionMatch ||
          (request.purchaseId != null
              ? !repeatTrip
              : !regularly && frequency < 2)) {
        continue;
      }
    }

    final estimate = estimateFor(id);
    final historyAmounts =
        received
            .where(
              (entry) =>
                  repeatTrip ||
                  (entry.line.bought.dimension ==
                          entry.line.planned.dimension &&
                      entry.line.bought.amount >= entry.line.planned.amount),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final bought = (repeatTrip || frequency >= 2)
        ? historyAmounts.firstOrNull
        : null;
    final reference = estimate?.low ?? bought?.line.bought;
    final stock = pantry[id];
    final status = matchingPantryUse(
      productId: id,
      dimension: product.dimension,
      pantry: stock,
      now: now,
    );
    final adjustment = reference != null && status == PantryUse.usable
        ? pantryAdjustment(
            rangeLow: reference,
            rangeHigh: estimate?.high ?? reference,
            pantry: stock,
            now: now,
          )
        : null;
    final amount = adjustment == null || adjustment.coversEstimate
        ? reference
        : adjustment.coversLowEnd
        ? adjustment.netHigh
        : adjustment.netLow;

    final basis = [
      if (explicit) 'Selected for this shop.',
      if (repeatTrip)
        'Bought on this confirmed trip.'
      else if (regularly && !request.selectionOnly)
        'Saved as buy regularly.'
      else if (frequency >= 2)
        'Bought on $frequency confirmed trips in the last 90 days.',
      if (estimate == null && bought != null)
        'Starting amount from a confirmed purchase on ${bought.date.day}/${bought.date.month}/${bought.date.year}.',
      if (estimate == null && bought == null) 'Set a shopping quantity.',
    ].join(' ');
    suggestions.add(
      GrocerySuggestion(
        product: product,
        explicitlySelected: explicit,
        source: basis,
        quantity: amount,
        estimate: estimate,
        stockUse: status,
        adjustment: adjustment,
        stock: stock,
        restrictionMatch: restrictionMatch,
        avoided: avoided,
      ),
    );
    if (!explicit) coveredFamilies.add(product.canonicalId);
  }

  return [
    ...suggestions.where((entry) => entry.explicitlySelected),
    ...suggestions.where((entry) => !entry.explicitlySelected),
  ];
}
