import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/persistence.dart';

class SelectedCategories extends Notifier<Set<String>> {
  @override
  Set<String> build() => loadSelectedCategories(ref.read(localStoreProvider));

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
    saveSelectedCategories(ref.read(localStoreProvider), next);
  }
}

final selectedCategoriesProvider =
    NotifierProvider<SelectedCategories, Set<String>>(SelectedCategories.new);
