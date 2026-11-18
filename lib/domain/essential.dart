import 'pantry.dart';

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
    this.stock = PantryUse.unrecorded,
    this.stocked = false,
    this.habit,
    this.purchaseCount = 0,
    this.contextKey = '',
    this.deferredUntil,
  });

  final String productId;
  final EssentialKind kind;

  /// Product ids in the cart that led to this suggestion.
  final List<String> triggeredBy;

  /// Null means the user has not answered yet.
  final EssentialDecision? decision;
  final PantryUse stock;
  final bool stocked;
  final String? habit;
  final int purchaseCount;
  final String contextKey;
  final DateTime? deferredUntil;

  bool get pending => decision == null && !stocked;
}
