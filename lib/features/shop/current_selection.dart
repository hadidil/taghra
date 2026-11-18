import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/product_catalog.dart';
import '../../data/save_coordinator.dart';
import '../../domain/product.dart';

const currentSelectionKey = 'taghra.manualSelection.v1';

List<Product> visibleSelection(
  Iterable<Product> products,
  Set<String> categories,
  Set<String> selected,
) => [
  for (final p in products)
    if (selected.contains(p.id) &&
        (categories.isEmpty || categories.contains(p.categoryId)))
      p,
];

class CurrentSelection extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.read(localStoreProvider);
    final raw = store.read(currentSelectionKey);
    if (raw == null) return {};
    try {
      final ids = (jsonDecode(raw) as List).cast<String>().toSet();
      if (!knownProductIds(store).containsAll(ids)) {
        throw const FormatException();
      }
      return ids;
    } catch (_) {
      store.reportCorruption(currentSelectionKey);
      return {};
    }
  }

  void toggle(String id) =>
      _set(state.contains(id) ? ({...state}..remove(id)) : {...state, id});
  void removeAll(Iterable<String> ids) => _set({...state}..removeAll(ids));
  void _set(Set<String> next) {
    final queue = ref.read(saveCoordinatorProvider);
    queue.checkEditable();
    state = next;
    final store = ref.read(localStoreProvider);
    queue.save(() {
      store.ensureWritable([currentSelectionKey]);
      return store.write(currentSelectionKey, jsonEncode(next.toList()));
    });
  }
}

final currentSelectionProvider =
    NotifierProvider<CurrentSelection, Set<String>>(CurrentSelection.new);
