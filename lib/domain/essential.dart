enum EssentialKind {
  frequent('Often needed'),
  occasionalPantry('Pantry staple'),
  householdMaintenance('Household item'),
  conditional('Depends on your cooking');

  const EssentialKind(this.label);
  final String label;
}

enum EssentialDecision { haveIt, notNeeded, remindLater }

/// "If any trigger product is in the cart, consider suggesting [productId]."
class EssentialRule {
  const EssentialRule({
    required this.productId,
    required this.kind,
    required this.triggers,
  });

  final String productId;
  final EssentialKind kind;
  final Set<String> triggers;
}

class EssentialSuggestion {
  const EssentialSuggestion({
    required this.productId,
    required this.kind,
    required this.triggeredBy,
    this.decision,
  });

  final String productId;
  final EssentialKind kind;

  /// Product ids in the cart that led to this suggestion.
  final List<String> triggeredBy;

  /// Null means the user has not answered yet.
  final EssentialDecision? decision;
}

/// Pure function. Never touches the cart. Products already in the cart
/// are never suggested again.
List<EssentialSuggestion> suggestEssentials({
  required Set<String> cartProductIds,
  required Map<String, EssentialDecision> decisions,
  required List<EssentialRule> rules,
}) {
  final result = <EssentialSuggestion>[];
  for (final rule in rules) {
    if (cartProductIds.contains(rule.productId)) continue;
    final triggeredBy = rule.triggers.where(cartProductIds.contains).toList();
    if (triggeredBy.isEmpty) continue;
    result.add(
      EssentialSuggestion(
        productId: rule.productId,
        kind: rule.kind,
        triggeredBy: triggeredBy,
        decision: decisions[rule.productId],
      ),
    );
  }
  return result;
}
