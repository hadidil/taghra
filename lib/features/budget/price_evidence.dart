import '../../core/format.dart';
import '../../domain/budget.dart';

String budgetStatusLabel(BudgetSummary summary) => switch (summary.status) {
  BudgetStatus.pending => 'Budget check pending',
  BudgetStatus.withinBudget => 'Within your ${summary.budget} budget',
  BudgetStatus.overBudget => 'Above your ${summary.budget} budget',
  BudgetStatus.variesByOffer => 'Fit depends on the offers you choose',
  BudgetStatus.complete => 'All cart items have current price evidence',
};

String budgetEvidenceText(BudgetSummary summary) {
  if (summary.totalOverflow) {
    return 'The recorded amounts are too large to total.';
  }
  if (summary.lines.isEmpty) return 'Add groceries to see a budget.';
  return [
    if (summary.hasCompleteEvidence)
      summary.observedLow == summary.observedHigh
          ? 'Current cart plan: ${summary.confirmedTotal}.'
          : 'Current cart plan: ${summary.confirmedTotal}. Observed range: ${summary.observedLow} to ${summary.observedHigh}.'
    else if (summary.confirmedCount > 0)
      'Known subtotal for ${summary.confirmedCount} of ${summary.lines.length} items: ${summary.confirmedTotal}.',
    if (summary.estimatedCount > 0)
      'Provisional estimates for ${summary.estimatedCount} other items: ${summary.reportedTotal}.',
    if (summary.unknownCount > 0)
      '${summary.unknownCount} items have an unknown current cost.',
    if (summary.status == BudgetStatus.overBudget)
      'Even the lowest observed costs for the priced items exceed the limit.',
  ].join(' ');
}

String lineEvidenceText(LineCost? line) {
  if (line == null) return 'No price recorded.';
  final quote = line.observation;
  if (quote == null) {
    return switch (line.reason) {
      NoPriceReason.otherCityOnly => 'Prices recorded in other cities.',
      NoPriceReason.incompatibleUnit =>
        'Saved quotes use an incompatible unit or package basis.',
      NoPriceReason.invalidProduct => 'Review this product or its cart unit.',
      NoPriceReason.futureObservation =>
        'Only future-dated price evidence is available.',
      NoPriceReason.invalidObservation => 'Review the recorded price details.',
      NoPriceReason.selectedOfferUnavailable => 'The selected quote is unavailable for this cart. Clear the selection to reconsider offers.',
      NoPriceReason.amountTooLarge =>
        'The requested amount is too large to price.',
      _ => 'No price recorded for this exact product.',
    };
  }
  return [
    switch (line.grade) {
      PriceGrade.confirmed => 'Known cost ${line.cost}.',
      PriceGrade.reported when line.cost != null =>
        'Provisional cost ${line.cost}.',
      PriceGrade.stale => 'Stale quote. Current cost unknown.',
      _ => 'Current cost unknown.',
    },
    '${quote.price.price} for ${quote.referenceQuantity} · ${quote.store.isEmpty ? 'Store unspecified' : quote.store}, ${quote.city} · ${formatDate(quote.observedAt)}.',
    '${quote.provenance} · ${quote.confidence.label} confidence.',
    if (quote.shoppingSource case final source?) '${source.label}.',
    if (quote.price.wholePacks == true && line.selected != null)
      'Whole-pack purchase: ${line.selected!.purchasable.format()}.',
    if (quote.price.wholePacks == null) 'Sale basis needs review.',
    if (line.item.priceQuoteKey != null) 'Selected offer.',
  ].join(' ');
}
