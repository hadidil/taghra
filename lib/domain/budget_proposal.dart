import '../core/money.dart';
import 'budget.dart';
import 'budget_mode.dart';
import 'cart_item.dart';
import 'price_observation.dart';
import 'product.dart';
import 'product_preference.dart';
import 'profile.dart';
import 'units.dart';

enum BudgetProposalKind {
  keep('Keep current choices'),
  reduceOptional('Reduce optional quantity'),
  cheaperPack('Choose a cheaper pack'),
  cheaperOffer('Choose a lower-priced offer'),
  alternative('Choose a supported alternative'),
  raiseLimit('Increase fixed budget');

  const BudgetProposalKind(this.label);
  final String label;
}

class BudgetProposal {
  const BudgetProposal({
    required this.kind,
    required this.before,
    required this.after,
    required this.reason,
    this.beforeLine,
    this.afterLine,
  });

  final BudgetProposalKind kind;
  final BudgetSummary before;
  final BudgetSummary after;
  final String reason;
  final LineCost? beforeLine;
  final LineCost? afterLine;

  bool sameReview(BudgetProposal other) =>
      (
        kind,
        reason,
        _summary(before),
        _summary(after),
        _line(beforeLine),
        _line(afterLine),
      ) ==
      (
        other.kind,
        other.reason,
        _summary(other.before),
        _summary(other.after),
        _line(other.beforeLine),
        _line(other.afterLine),
      );

  static Object _summary(BudgetSummary summary) => (
    summary.mode,
    summary.budget,
    summary.status,
    summary.confirmedTotal,
    summary.observedLow,
    summary.observedHigh,
    summary.confirmedCount,
    summary.reportedTotal,
    summary.estimatedCount,
    summary.unknownCount,
  );

  static Object? _line(LineCost? line) => line == null
      ? null
      : (
          line.item.productId,
          line.item.revision,
          line.item.quantity,
          line.item.quantityEdited,
          line.item.priority,
          line.observation?.key,
          line.cost,
        );
}

class BudgetInputs {
  const BudgetInputs({
    required this.items,
    required this.observations,
    required this.profile,
    required this.city,
    required this.products,
    required this.preferences,
  });

  final List<CartItem> items;
  final List<PriceObservation> observations;
  final HouseholdProfile profile;
  final String? city;
  final Map<String, Product> products;
  final Map<String, ProductPreference> preferences;

  BudgetSummary calculate(DateTime now, {List<CartItem>? cart, Money? limit}) =>
      calculateBudget(
        items: cart ?? items,
        observations: observations,
        budget: limit ?? profile.budget,
        now: now,
        city: city,
        products: products,
        mode: profile.budgetMode,
        preferredSource: profile.shoppingSource,
      );

  List<BudgetProposal> proposals(DateTime now) {
    final baseline = calculate(now);
    if (items.isEmpty) return const [];
    final result = <BudgetProposal>[
      BudgetProposal(
        kind: BudgetProposalKind.keep,
        before: baseline,
        after: baseline,
        reason: 'Continue with the current quantities and price choices.',
      ),
    ];
    if (baseline.totalOverflow ||
        profile.budgetMode == BudgetMode.estimate ||
        baseline.status == BudgetStatus.withinBudget) {
      return result;
    }

    final canChangeVariant =
        !profile.hasUnansweredRestrictions && !profile.hasConfirmedRestrictions;
    for (final line in baseline.lines) {
      final item = line.item;
      if (line.grade != PriceGrade.confirmed ||
          item.priority == ItemPriority.essential) {
        continue;
      }
      final product = products[item.productId]!;
      if (profile.hasRestrictionMatch(product)) continue;

      void offer(BudgetProposalKind kind, CartItem after, String reason) {
        final proposed = calculate(
          now,
          cart: [
            for (final current in items)
              identical(current, item) ? after : current,
          ],
        );
        final proposedLine = proposed.lineFor(after.productId)!;
        if (proposed.totalOverflow ||
            proposedLine.grade != PriceGrade.confirmed ||
            proposedLine.cost!.compareTo(line.cost!) >= 0) {
          return;
        }
        result.add(
          BudgetProposal(
            kind: kind,
            before: baseline,
            after: proposed,
            beforeLine: line,
            afterLine: proposedLine,
            reason: reason,
          ),
        );
      }

      if (!item.quantityEdited && item.priority == ItemPriority.optional) {
        final smaller = _smallerQuantity(line);
        if (smaller != null) {
          offer(
            BudgetProposalKind.reduceOptional,
            item.copyWith(
              quantity: smaller,
              quantityEdited: true,
              priceQuoteKey: line.observation!.key,
            ),
            'Buy a smaller amount of this optional item using the same dated quote.',
          );
        }
      }

      final cheaper =
          line.offers
              .where(
                (candidate) =>
                    candidate.cost < line.cost! &&
                    (!item.quantityEdited ||
                        candidate.purchasable == item.quantity) &&
                    (candidate.observation.price.wholePacks != true ||
                        product.form == ProductForm.sealedPack ||
                        canChangeVariant),
              )
              .toList()
            ..sort((a, b) => a.cost.compareTo(b.cost));
      if (cheaper.isNotEmpty) {
        final choice = cheaper.first;
        final pack = choice.observation.price.wholePacks == true;
        offer(
          pack
              ? BudgetProposalKind.cheaperPack
              : BudgetProposalKind.cheaperOffer,
          item.copyWith(
            quantity: choice.purchasable,
            quantityEdited:
                item.quantityEdited || choice.purchasable != item.quantity,
            priceQuoteKey: choice.observation.key,
          ),
          pack
              ? 'A dated quote for this product costs less at the required whole-pack quantity.'
              : 'A dated local offer has a lower cost for the quantity requested.',
        );
      }

      if (!item.quantityEdited && canChangeVariant) {
        final alternative = _alternateProduct(item, now);
        if (alternative != null) {
          final isVariant =
              products[alternative.productId]!.genericProductId ==
              item.productId;
          offer(
            BudgetProposalKind.alternative,
            alternative,
            isVariant
                ? 'The recorded contents of this related variant cover the requested amount. Review the exact product and label.'
                : 'You marked this staple as one you buy. The quote uses the same shopping quantity. Review how you plan to use it and check the label.',
          );
        }
      }
    }

    if (baseline.mode == BudgetMode.fixed &&
        baseline.hasCompleteEvidence &&
        baseline.observedHigh > baseline.budget) {
      final limit = baseline.observedHigh;
      result.add(
        BudgetProposal(
          kind: BudgetProposalKind.raiseLimit,
          before: baseline,
          after: calculate(now, limit: limit),
          reason: 'Keep the cart and raise the fixed limit to cover the displayed evidence.',
        ),
      );
    }
    return result;
  }

  Quantity? _smallerQuantity(LineCost line) {
    final item = line.item;
    final price = line.observation!.price;
    final amount = item.quantity.amount;
    final reference = item.rangeLow;
    final int proposed;
    if (price.wholePacks == true) {
      proposed = line.selected!.purchasable.amount - price.packSize.amount;
    } else if (reference != null &&
        reference.amount > 0 &&
        reference.amount < amount) {
      proposed = reference.amount;
    } else {
      proposed = amount - ((amount - 1) ~/ 4 + 1);
    }
    if (proposed <= 0 || proposed >= amount) return null;
    return Quantity.base(proposed, item.quantity.dimension);
  }

  CartItem? _alternateProduct(CartItem item, DateTime now) {
    final candidates = <(Money, CartItem)>[];
    for (final product in products.values) {
      if (product.isUnavailable ||
          preferences[product.id] == ProductPreference.avoid ||
          items.any((line) => line.productId == product.id)) {
        continue;
      }
      final quantity = _alternativeQuantity(item, product);
      if (quantity == null) continue;
      final draft = CartItem(
        productId: product.id,
        quantity: quantity,
        quantityEdited: true,
        planningId: item.planningId,
        priority: item.priority,
        source: item.source,
        notes: item.notes,
        categoryId: item.categoryId,
        displayUnit: product.defaultUnit,
      );
      final line = calculate(now, cart: [draft]).lines.single;
      final offers = line.offers.toList()
        ..sort((a, b) => a.cost.compareTo(b.cost));
      if (offers.isEmpty) continue;
      final selected = offers.first;
      candidates.add((
        selected.cost,
        draft.copyWith(
          quantity: selected.purchasable,
          priceQuoteKey: selected.observation.key,
        ),
      ));
    }
    candidates.sort((a, b) => a.$1.compareTo(b.$1));
    return candidates.firstOrNull?.$2;
  }

  Quantity? _alternativeQuantity(CartItem item, Product product) {
    final contents = product.packContents;
    if (product.genericProductId == item.productId &&
        product.form == ProductForm.sealedPack &&
        contents != null &&
        contents.dimension == item.quantity.dimension &&
        contents.amount > 0) {
      return Quantity.of(
        (item.quantity.amount - 1) ~/ contents.amount + 1,
        Unit.pack,
      );
    }

    // A small set of staple options. Compare purchase quantities only.
    const stapleOptions = {'pasta', 'rice', 'couscous'};
    final preference = preferences[product.id];
    if (stapleOptions.contains(item.productId) &&
        stapleOptions.contains(product.id) &&
        (preference == ProductPreference.buyRegularly ||
            preference == ProductPreference.buyOccasionally) &&
        product.accepts(item.quantity)) {
      return item.quantity;
    }
    return null;
  }
}
