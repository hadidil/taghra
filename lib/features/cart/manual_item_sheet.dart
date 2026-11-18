import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../data/product_catalog.dart';
import '../../domain/cart_item.dart';
import '../../domain/category.dart';
import '../../domain/product.dart';
import '../../domain/units.dart';
import '../profile/restriction_warnings.dart';
import 'cart_provider.dart';

Future<void> showManualItemSheet(
  BuildContext context, {
  Product? product,
  CartItem? item,
  Product? variantOf,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) =>
      ManualItemSheet(product: product, item: item, variantOf: variantOf),
);

Future<void> showAddCartItem(BuildContext context) async {
  final choice =
      await showModalBottomSheet<({Product? product, Product? variantOf})>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const _CatalogPicker(),
      );
  if (choice != null && context.mounted) {
    await showManualItemSheet(
      context,
      product: choice.product,
      variantOf: choice.variantOf,
    );
  }
}

class _CatalogPicker extends ConsumerStatefulWidget {
  const _CatalogPicker();
  @override
  ConsumerState<_CatalogPicker> createState() => _CatalogPickerState();
}

class _CatalogPickerState extends ConsumerState<_CatalogPicker> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final products = ref
        .watch(productCatalogProvider)
        .products
        .where((p) => p.matches(_query));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(
          children: [
            const Text('Add a grocery item'),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                key: const Key('manual-catalog-search'),
                decoration: const InputDecoration(
                  labelText: 'Search products or aliases',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Add custom item'),
              onTap: () =>
                  Navigator.pop(context, (product: null, variantOf: null)),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final p in products)
                    ListTile(
                      title: Text(p.name),
                      subtitle: Text('Buy in ${p.defaultUnit.label}'),
                      onTap: () =>
                          Navigator.pop(context, (product: p, variantOf: null)),
                      trailing: p.form == ProductForm.sealedPack
                          ? null
                          : IconButton(
                              tooltip: 'Create a sealed pack of ${p.name}',
                              icon: const Icon(Icons.inventory_2_outlined),
                              onPressed: () => Navigator.pop(context, (
                                product: null,
                                variantOf: p,
                              )),
                            ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ManualItemSheet extends ConsumerStatefulWidget {
  const ManualItemSheet({super.key, this.product, this.item, this.variantOf});
  final Product? product;
  final CartItem? item;
  final Product? variantOf;
  @override
  ConsumerState<ManualItemSheet> createState() => _ManualItemSheetState();
}

class _ManualItemSheetState extends ConsumerState<ManualItemSheet> {
  late final String _id;
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _notes;
  final _contents = TextEditingController();
  late Unit _unit;
  Unit _contentsUnit = Unit.g;
  late ProductForm _form;
  late String _category;
  late ItemPriority _priority;
  bool _merge = false;
  bool _saving = false;
  String? _error;

  bool get _creating => widget.product == null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    final item = widget.item;
    _id = p?.id ?? 'custom:${newLocalId()}';
    _name = TextEditingController(
      text:
          p?.name ??
          (widget.variantOf == null ? '' : '${widget.variantOf!.name} pack'),
    );
    _form =
        p?.form ??
        (widget.variantOf == null
            ? ProductForm.generic
            : ProductForm.sealedPack);
    _unit = _form == ProductForm.sealedPack
        ? Unit.pack
        : item?.displayUnit ?? p?.defaultUnit ?? Unit.each;
    if (p != null && !p.units.contains(_unit)) _unit = p.defaultUnit;
    _amount = TextEditingController(
      text: item == null
          ? '1'
          : item.quantity.dimension == _unit.dimension
          ? item.quantity.numberIn(_unit)
          : '',
    );
    _notes = TextEditingController(text: item?.notes ?? '');
    _category =
        item?.categoryId ??
        p?.categoryId ??
        widget.variantOf?.categoryId ??
        'other';
    _priority = item?.priority ?? ItemPriority.flexible;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _notes.dispose();
    _contents.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    try {
      final quantity = Quantity.parse(_amount.text, _unit);
      final existing = widget.product;
      final contents =
          _creating &&
              _form == ProductForm.sealedPack &&
              _contents.text.trim().isNotEmpty
          ? Quantity.parse(_contents.text, _contentsUnit)
          : existing?.packContents;
      final product = Product(
        id: _id,
        name: _name.text.trim(),
        categoryId: existing?.categoryId ?? _category,
        aliases: existing?.aliases ?? widget.variantOf?.aliases ?? const [],
        defaultUnit: existing?.defaultUnit ?? _unit,
        form: _form,
        packContents: contents,
        genericProductId:
            existing?.genericProductId ?? widget.variantOf?.canonicalId,
        isCustom: existing?.isCustom ?? true,
      );
      setState(() {
        _saving = true;
        _error = null;
      });
      final saved = await ref
          .read(cartProvider.notifier)
          .saveManual(
            product: product,
            quantity: quantity,
            displayUnit: _unit,
            categoryId: _category,
            priority: _priority,
            notes: _notes.text.trim(),
            editing: widget.item != null,
            merge: _merge,
          );
      if (!mounted) return;
      setState(() => _saving = false);
      if (saved) {
        Navigator.pop(context);
      } else {
        setState(() => _error = 'Not saved yet. Use Retry in the save banner.');
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save. Review the save banner.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.product;
    final duplicate =
        widget.item == null &&
        ref.watch(cartProvider).any((i) => i.productId == _id);
    final units = _form == ProductForm.sealedPack
        ? [Unit.pack]
        : _creating
        ? Unit.values.where((u) => u != Unit.pack).toList()
        : existing!.units;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.item == null ? 'Add grocery item' : 'Edit grocery item',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if ((existing ?? widget.variantOf) case final product?)
              ProductRestrictionWarnings(product: product),
            TextField(
              key: const Key('manual-name'),
              controller: _name,
              readOnly: !_creating && !existing!.isCustom,
              maxLength: 160,
              decoration: const InputDecoration(labelText: 'Item name'),
            ),
            if (_creating)
              DropdownButtonFormField<ProductForm>(
                initialValue: _form,
                decoration: const InputDecoration(labelText: 'Purchase form'),
                items: const [
                  DropdownMenuItem(
                    value: ProductForm.generic,
                    child: Text('Generic product'),
                  ),
                  DropdownMenuItem(
                    value: ProductForm.loose,
                    child: Text('Loose goods'),
                  ),
                  DropdownMenuItem(
                    value: ProductForm.sealedPack,
                    child: Text('Sealed pack'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _form = value;
                      _unit = value == ProductForm.sealedPack
                          ? Unit.pack
                          : Unit.each;
                      _amount.text = '1';
                    });
                  }
                },
              ),
            if (widget.item != null &&
                !existing!.accepts(widget.item!.quantity))
              Text(
                'Legacy quantity: ${widget.item!.quantity.format()}. Enter the amount in an appropriate unit. No conversion has been assumed.',
              ),
            TextField(
              key: const Key('manual-quantity'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _form == ProductForm.sealedPack
                    ? 'Number of whole packs'
                    : 'Quantity',
              ),
            ),
            DropdownButtonFormField<Unit>(
              key: ValueKey('manual-unit-${_unit.name}'),
              initialValue: _unit,
              decoration: const InputDecoration(labelText: 'Unit'),
              items: [
                for (final u in units)
                  DropdownMenuItem(value: u, child: Text(u.label)),
              ],
              onChanged: (u) {
                if (u != null) {
                  setState(() {
                    if (u.dimension == _unit.dimension) {
                      try {
                        _amount.text = Quantity.parse(
                          _amount.text,
                          _unit,
                        ).numberIn(u);
                      } on FormatException {
                        /* Keep invalid input for review. */
                      }
                    } else {
                      _amount.clear();
                    }
                    _unit = u;
                  });
                }
              },
            ),
            if (_form == ProductForm.sealedPack) ...[
              const Text(
                'Whole packs only. Pack weight/volume is unknown unless you enter it.',
              ),
              if (_creating) ...[
                TextField(
                  key: const Key('manual-pack-contents'),
                  controller: _contents,
                  decoration: const InputDecoration(
                    labelText: 'Contents of one pack (optional)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
                DropdownButtonFormField<Unit>(
                  key: const Key('manual-pack-contents-unit'),
                  initialValue: _contentsUnit,
                  decoration: const InputDecoration(
                    labelText: 'Pack contents unit',
                  ),
                  items: [
                    for (final u in Unit.values.where((u) => u != Unit.pack))
                      DropdownMenuItem(value: u, child: Text(u.label)),
                  ],
                  onChanged: (u) {
                    if (u == null) return;
                    setState(() {
                      if (u.dimension != _contentsUnit.dimension) {
                        _contents.clear();
                      } else if (_contents.text.trim().isNotEmpty) {
                        try {
                          _contents.text = Quantity.parse(
                            _contents.text,
                            _contentsUnit,
                          ).numberIn(u);
                        } on FormatException {
                          _error =
                              'Review the pack contents after changing units.';
                        }
                      }
                      _contentsUnit = u;
                    });
                  },
                ),
              ] else if (existing?.packContents != null)
                Text(
                  'One pack contains ${existing!.packContents!.format()} (user-entered).',
                ),
            ],
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                for (final c in kCategories)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (c) {
                if (c != null) setState(() => _category = c);
              },
            ),
            DropdownButtonFormField<ItemPriority>(
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: [
                for (final p in ItemPriority.values)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
              onChanged: (p) {
                if (p != null) setState(() => _priority = p);
              },
            ),
            TextField(
              key: const Key('manual-notes'),
              controller: _notes,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            if (duplicate)
              CheckboxListTile(
                value: _merge,
                contentPadding: EdgeInsets.zero,
                title: const Text('Add quantity to the existing item'),
                subtitle: const Text(
                  'Same product ID and compatible units only. Existing notes, category and priority are kept.',
                ),
                onChanged: (value) => setState(() => _merge = value ?? false),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const Text(
              'This saves your item and cart. Saved preferences are not changed.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('manual-save'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save item'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
