import 'product.dart';

enum RestrictionKind {
  allergy('Allergy'),
  dietary('Dietary restriction');

  const RestrictionKind(this.label);
  final String label;
}

enum Allergen {
  milk('Milk', {'milk', 'butter', 'cheese', 'yogurt'}),
  egg('Egg', {'eggs', 'pasta'}),
  wheat('Wheat', {'flour', 'bread', 'pasta', 'semolina'}),
  fish('Fish', {'sardines', 'tuna'}),
  peanuts('Peanuts', {}),
  treeNuts('Tree nuts', {}),
  soy('Soy', {}),
  sesame('Sesame', {}),
  shellfish('Shellfish', {});

  const Allergen(this.label, this.possibleProducts);
  final String label;

  /// Generic identities that merit review. This is not label evidence.
  final Set<String> possibleProducts;
}

class FoodRestriction {
  const FoodRestriction.allergen(this.kind, Allergen target)
    : allergen = target,
      productId = null;

  const FoodRestriction.product(this.kind, String target)
    : productId = target,
      allergen = null;

  final RestrictionKind kind;
  final Allergen? allergen;
  final String? productId;

  bool matches(Product product) {
    final target = productId;
    if (target != null) {
      return target == product.id || target == product.genericProductId;
    }
    final possible = allergen!.possibleProducts;
    return possible.contains(product.id) ||
        possible.contains(product.genericProductId);
  }

  @override
  bool operator ==(Object other) =>
      other is FoodRestriction &&
      other.kind == kind &&
      other.allergen == allergen &&
      other.productId == productId;

  @override
  int get hashCode => Object.hash(kind, allergen, productId);
}
