import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';
import '../../domain/product_preference.dart';

/// Only products the user explicitly set appear in this map.
/// A missing key means "unknown", never "disliked".
class ProductPreferences extends Notifier<Map<String, ProductPreference>> {
  @override
  Map<String, ProductPreference> build() =>
      loadProductPreferences(ref.read(localStoreProvider));

  void _set(Map<String, ProductPreference> next) {
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    ref
        .read(saveCoordinatorProvider)
        .save(() => saveProductPreferences(store, next));
  }

  void set(String productId, ProductPreference pref) {
    _set({...state, productId: pref});
  }

  void clear(String productId) {
    _set({...state}..remove(productId));
  }
}

final productPreferencesProvider =
    NotifierProvider<ProductPreferences, Map<String, ProductPreference>>(
      ProductPreferences.new,
    );
