import 'package:flutter_riverpod/flutter_riverpod.dart';

class SelectedCategories extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void toggle(String id) {
    final next = {...state};
    if (!next.remove(id)) next.add(id);
    state = next;
  }
}

final selectedCategoriesProvider =
    NotifierProvider<SelectedCategories, Set<String>>(SelectedCategories.new);
