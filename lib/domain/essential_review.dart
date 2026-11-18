import 'dart:convert';

import 'cart_item.dart';
import 'essential.dart';
import 'pantry.dart';
import 'product.dart';
import 'product_preference.dart';
import 'profile.dart';
import 'quantity_engine.dart';
import 'shopping.dart';

const kEssentialDeferral = Duration(days: 1);
const _historyWindow = Duration(days: 90);

class EssentialReview {
  const EssentialReview({
    required this.decision,
    required this.answeredAt,
    required this.expiresAt,
    required this.contextKey,
  });

  final EssentialDecision decision;
  final DateTime answeredAt;
  final DateTime expiresAt;
  final String contextKey;

  bool applies({
    required String context,
    required DateTime now,
    required PantryItem? stock,
    required DateTime? lastTrip,
  }) {
    if (now.isBefore(answeredAt) || !now.isBefore(expiresAt)) return false;
    return switch (decision) {
      EssentialDecision.notNeeded =>
        contextKey == context &&
            (lastTrip == null || !lastTrip.isAfter(answeredAt)),
      EssentialDecision.haveIt =>
        stock == null ||
            !stock.confirmedAt.isAfter(answeredAt) ||
            stock.confirmedAt.isAfter(now),
      EssentialDecision.remindLater => true,
    };
  }
}

Duration reviewDuration(EssentialDecision decision, HouseholdProfile profile) {
  return switch (decision) {
    EssentialDecision.haveIt => kPantryConfirmationMaxAge,
    EssentialDecision.remindLater => kEssentialDeferral,
    EssentialDecision.notNeeded =>
      profile.shoppingFrequency == ShoppingFrequency.twiceWeekly ||
              profile.cadence == ShoppingCadence.topUp
          ? const Duration(hours: 84)
          : const Duration(days: 7),
  };
}

List<EssentialSuggestion> suggestEssentials({
  required List<EssentialRule> rules,
  required List<CartItem> cart,
  required Map<String, Product> products,
  required Map<String, PantryItem> pantry,
  required Map<String, ProductPreference> preferences,
  required HouseholdProfile profile,
  required List<Purchase> purchases,
  required Map<String, EssentialReview> reviews,
  required QuantityEstimate? Function(String productId) estimate,
  required DateTime now,
}) {
  if (cart.isEmpty) return const [];
  final activeIds = {
    for (final item in cart) item.productId,
    for (final item in cart) ?products[item.productId]?.genericProductId,
  };

  DateTime? lastTrip;
  final purchaseIds = <String, Set<String>>{};
  for (final purchase in purchases) {
    final date = purchase.completedAt;
    if (date.isAfter(now) || date.isBefore(purchase.startedAt)) continue;
    if (lastTrip == null || date.isAfter(lastTrip)) lastTrip = date;
    if (now.difference(date) > _historyWindow) continue;
    for (final line in purchase.items) {
      if (line.substituteName != null ||
          products[line.productId]?.accepts(line.bought) != true) {
        continue;
      }
      purchaseIds.putIfAbsent(line.productId, () => {}).add(purchase.id);
    }
  }

  final result = <EssentialSuggestion>[];
  for (final rule in rules) {
    final id = rule.productId;
    final product = products[id];
    final preference = preferences[id];
    if (product == null ||
        activeIds.contains(id) ||
        preference == ProductPreference.avoid ||
        profile.hasRestrictionMatch(product)) {
      continue;
    }

    final triggers = rule.triggers.where(activeIds.contains).toList();
    final frequency = profile.consumption[id];
    final frequent =
        frequency == ConsumptionFrequency.daily ||
        frequency == ConsumptionFrequency.severalWeekly ||
        frequency == ConsumptionFrequency.weekly;
    final regular = preference == ProductPreference.buyRegularly || frequent;
    final stock = pantry[id];
    final stockUse = matchingPantryUse(
      productId: id,
      dimension: product.dimension,
      pantry: stock,
      now: now,
    );
    final needsStock =
        stockUse == PantryUse.outOfStock || stockUse == PantryUse.lowStock;
    final repeatCount = purchaseIds[id]?.length ?? 0;
    if (triggers.isEmpty &&
        !(needsStock &&
            (regular ||
                (rule.kind == EssentialKind.frequent && repeatCount >= 2)))) {
      continue;
    }
    final scope = [
      for (final item in cart)
        if (triggers.isEmpty ||
            rule.triggers.contains(item.productId) ||
            rule.triggers.contains(products[item.productId]?.genericProductId))
          item.planningId ?? item.productId,
    ]..sort();
    final context = jsonEncode(scope);
    final review = reviews[id];
    final answer =
        review != null &&
            review.applies(
              context: context,
              now: now,
              stock: stock,
              lastTrip: lastTrip,
            )
        ? review.decision
        : null;

    final range = estimate(id);
    final stocked =
        stockUse == PantryUse.usable &&
        (range == null || stock!.quantity!.amount >= range.high.amount);

    result.add(
      EssentialSuggestion(
        productId: id,
        kind: rule.kind,
        triggeredBy: triggers,
        decision: answer,
        stock: stockUse,
        stocked: stocked,
        habit:
            frequency?.label ??
            switch (preference) {
              ProductPreference.buyRegularly => 'Buy regularly',
              ProductPreference.buyOccasionally => 'Buy occasionally',
              ProductPreference.alreadyHave =>
                'Previously marked as already owned',
              _ => null,
            },
        purchaseCount: repeatCount >= 2 ? repeatCount : 0,
        contextKey: context,
        deferredUntil: answer == EssentialDecision.remindLater
            ? review!.expiresAt
            : null,
      ),
    );
  }
  return result;
}
