import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/category.dart';
import '../domain/product.dart';
import '../domain/units.dart';
import 'local_store.dart';
import 'seed_products.dart';

const customProductsKey = 'taghra.customProducts.v1';

Map<String, Object?> productToJson(Product p) => {
  'id': p.id,
  'name': p.name,
  'categoryId': p.categoryId,
  'aliases': p.aliases,
  'defaultUnit': p.defaultUnit.name,
  'form': p.form.name,
  'genericProductId': p.genericProductId,
  'packContents': p.packContents == null
      ? null
      : {
          'amount': p.packContents!.amount,
          'dimension': p.packContents!.dimension.name,
        },
};

Product productFromJson(Map<String, dynamic> json) {
  final contents = json['packContents'] as Map?;
  final product = Product(
    id: json['id'] as String,
    name: json['name'] as String,
    categoryId: json['categoryId'] as String,
    aliases: List<String>.from(json['aliases'] as List? ?? const []),
    defaultUnit: Unit.values.byName(json['defaultUnit'] as String),
    form: ProductForm.values.byName(json['form'] as String),
    genericProductId: json['genericProductId'] as String?,
    packContents: contents == null
        ? null
        : Quantity.base(
            contents['amount'] as int,
            Dimension.values.byName(contents['dimension'] as String),
          ),
    isCustom: true,
  );
  product.validate();
  if (!product.id.startsWith('custom:') ||
      !kCategories.any((c) => c.id == product.categoryId)) {
    throw const FormatException('Invalid custom product identity');
  }
  return product;
}

Map<String, Product> loadCustomProducts(LocalStore store) {
  final raw = store.read(customProductsKey);
  if (raw == null) return {};
  try {
    final list = jsonDecode(raw) as List;
    final products = <String, Product>{};
    for (final entry in list) {
      try {
        final product = productFromJson(
          Map<String, dynamic>.from(entry as Map),
        );
        if (products.containsKey(product.id)) throw const FormatException();
        products[product.id] = product;
      } catch (_) {
        store.reportCorruption(customProductsKey);
      }
    }
    return products;
  } catch (_) {
    store.reportCorruption(customProductsKey);
    return {};
  }
}

String encodeCustomProducts(Map<String, Product> products) =>
    jsonEncode([for (final p in products.values) productToJson(p)]);

Set<String> knownProductIds(LocalStore store) => {
  for (final p in kSeedProducts) p.id,
  ...loadCustomProducts(store).keys,
};

class ProductCatalog {
  ProductCatalog(Iterable<Product> products)
    : products = List.unmodifiable(products);
  final List<Product> products;
  Product byId(String id) => products.firstWhere(
    (p) => p.id == id,
    orElse: () => Product(
      id: id,
      name: 'Unavailable product ($id)',
      categoryId: 'other',
      isUnavailable: true,
    ),
  );
}

class CustomProducts extends Notifier<Map<String, Product>> {
  @override
  Map<String, Product> build() =>
      loadCustomProducts(ref.read(localStoreProvider));

  /// Called only after the catalog/cart transaction is acknowledged.
  void publish(Map<String, Product> products) => state = products;
}

final customProductsProvider =
    NotifierProvider<CustomProducts, Map<String, Product>>(CustomProducts.new);
final productCatalogProvider = Provider<ProductCatalog>(
  (ref) => ProductCatalog([
    ...kSeedProducts,
    ...ref.watch(customProductsProvider).values,
  ]),
);
