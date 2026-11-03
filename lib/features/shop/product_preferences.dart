import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/product_preference.dart';

/// Only products the user explicitly set appear in this map.
/// A missing key means "unknown", never "disliked".
class ProductPreferences extends Notifier<Map<String, ProductPreference>> {
  @override
  Map<String, ProductPreference> build() => {};

  void set(String productId, ProductPreference pref) {
    state = {...state, productId: pref};
  }

  void clear(String productId) {
    final next = {...state}..remove(productId);
    state = next;
  }
}

final productPreferencesProvider =
    NotifierProvider<ProductPreferences, Map<String, ProductPreference>>(
      ProductPreferences.new,
    );
