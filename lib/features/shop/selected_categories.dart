import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/save_coordinator.dart';
import '../../data/persistence.dart';

class SelectedCategories extends Notifier<Set<String>> {
  @override
  Set<String> build() => loadSelectedCategories(ref.read(localStoreProvider));

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    ref.read(saveCoordinatorProvider).checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    ref
        .read(saveCoordinatorProvider)
        .save(() => saveSelectedCategories(store, next));
  }
}

final selectedCategoriesProvider =
    NotifierProvider<SelectedCategories, Set<String>>(SelectedCategories.new);
