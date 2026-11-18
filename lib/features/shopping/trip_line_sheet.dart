import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/save_coordinator.dart';
import '../../data/product_catalog.dart';
import '../../domain/shopping.dart';
import '../../domain/units.dart';
import '../../domain/product.dart';
import '../cart/cart_provider.dart';
import '../cart/quantity_editor.dart';
import '../profile/restriction_warnings.dart';
import 'shopping_providers.dart';

Future<void> showTripLineSheet(BuildContext context, TripLine line) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => TripLineSheet(line: line),
  );
}

class TripLineSheet extends ConsumerStatefulWidget {
  const TripLineSheet({super.key, required this.line});

  final TripLine line;

  @override
  ConsumerState<TripLineSheet> createState() => _TripLineSheetState();
}

class _TripLineSheetState extends ConsumerState<TripLineSheet> {
  late Quantity _bought;
  late bool _checked;
  late final TextEditingController _paid;
  late final TextEditingController _substitute;
  String? _error;

  @override
  void initState() {
    super.initState();
    final l = widget.line;
    _bought = l.bought;
    _checked = l.checked;
    _paid = TextEditingController(
      text: l.paid == null ? '' : l.paid.toString().replaceAll(' MAD', ''),
    );
    _substitute = TextEditingController(text: l.substituteName ?? '');
  }

  @override
  void dispose() {
    _paid.dispose();
    _substitute.dispose();
    super.dispose();
  }

  Money? _tryParse(String text) {
    try {
      return Money.parse(text);
    } on FormatException {
      return null;
    }
  }

  void _increase() => setState(() => _bought = _bought + quantityStep(_bought));

  void _decrease() {
    final step = quantityStep(_bought);
    if (_bought.amount - step.amount <= 0) return;
    setState(() => _bought = _bought.minusFloorZero(step));
  }

  Future<void> _editQuantity(Product product) async {
    final edit = await showQuantityEditor(
      context,
      product: product,
      quantity: _bought,
    );
    if (!mounted || edit == null) return;
    setState(() => _bought = edit.quantity);
  }

  Future<void> _save() async {
    final priceText = _paid.text.trim();
    Money? paid;
    if (priceText.isNotEmpty) {
      paid = _tryParse(priceText);
      if (paid == null || paid.centimes <= 0) {
        setState(() => _error = 'Enter the total you paid, like 12.50');
        return;
      }
    }
    final sub = _substitute.text.trim();

    ref
        .read(activeTripProvider.notifier)
        .updateLine(
          widget.line.productId,
          (l) => l.copyWith(
            bought: _bought,
            checked: _checked,
            paid: paid,
            clearPaid: paid == null,
            substituteName: sub.isEmpty ? null : sub,
            clearSubstitute: sub.isEmpty,
          ),
        );
    try {
      await ref.read(saveCoordinatorProvider).flush();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Not saved yet. Use Retry in the save banner.');
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final product = ref
        .read(productCatalogProvider)
        .byId(widget.line.productId);
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(product.name, style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Planned: ${widget.line.planned.format()}'),
          const SizedBox(height: 12),
          Text('Quantity you are actually taking', style: textTheme.bodySmall),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Take less',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: _decrease,
              ),
              Tooltip(
                message: 'Edit bought quantity',
                child: TextButton(
                  onPressed: product.accepts(_bought)
                      ? () => _editQuantity(product)
                      : null,
                  child: Text(_bought.format(), style: textTheme.titleMedium),
                ),
              ),
              IconButton(
                tooltip: 'Take more',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: _increase,
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _paid,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Total paid (MAD, optional)',
              helperText: 'For the whole quantity above, not per kg. Leave empty if unknown.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _substitute,
            decoration: const InputDecoration(
              labelText: 'Bought something else instead? (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _substitute,
            builder: (context, value, child) => ProductRestrictionWarnings(
              product: product,
              substitution: value.text.trim().isNotEmpty,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('In my basket'),
            subtitle: const Text('You will confirm everything before saving.'),
            value: _checked,
            onChanged: (v) => setState(() => _checked = v),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
    );
  }
}
