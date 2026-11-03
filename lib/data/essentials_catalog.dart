import '../domain/essential.dart';

/// HEURISTICS: commonly related items, not verified facts about any
/// household. Edit freely. These are optional checks, never required.
const kEssentialRules = [
  EssentialRule(
    productId: 'garlic',
    kind: EssentialKind.frequent,
    triggers: {'pasta', 'chicken', 'tomatoes', 'potatoes'},
  ),
  EssentialRule(
    productId: 'tomato_paste',
    kind: EssentialKind.occasionalPantry,
    triggers: {'pasta', 'chicken'},
  ),
  EssentialRule(
    productId: 'cooking_oil',
    kind: EssentialKind.occasionalPantry,
    triggers: {'chicken', 'potatoes', 'eggs'},
  ),
  EssentialRule(
    productId: 'salt',
    kind: EssentialKind.occasionalPantry,
    triggers: {'chicken', 'potatoes', 'eggs'},
  ),
  EssentialRule(
    productId: 'sugar',
    kind: EssentialKind.occasionalPantry,
    triggers: {'tea'},
  ),
];
