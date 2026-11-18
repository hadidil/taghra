import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../domain/pantry.dart';
import '../../domain/product.dart';
import '../../domain/units.dart';
import 'pantry_providers.dart';

Future<void> showPantryItemSheet(BuildContext context, Product product) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PantryItemSheet(product: product),
  );
}

Unit _unitFor(Quantity q) {
  if (q.dimension == Dimension.mass) return q.amount >= 1000 ? Unit.kg : Unit.g;
  if (q.dimension == Dimension.volume) {
    return q.amount >= 1000 ? Unit.l : Unit.ml;
  }
  return Unit.values.firstWhere((u) => u.dimension == q.dimension);
}

class PantryItemSheet extends ConsumerStatefulWidget {
  const PantryItemSheet({super.key, required this.product});

  final Product product;

  @override
  ConsumerState<PantryItemSheet> createState() => _PantryItemSheetState();
}

class _PantryItemSheetState extends ConsumerState<PantryItemSheet> {
  late StockLevel _level;
  late Unit _unit;
  late final TextEditingController _quantity;
  DateTime? _bestBefore;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(pantryProvider)[widget.product.id];
    _level = existing?.level ?? StockLevel.have;
    final q = existing?.quantity;
    _unit = q != null && widget.product.accepts(q)
        ? _unitFor(q)
        : widget.product.defaultUnit;
    _quantity = TextEditingController(
      text: q == null || q.dimension != _unit.dimension
          ? ''
          : q.numberIn(_unit),
    );
    _bestBefore = existing?.bestBefore;
    if (q != null && !widget.product.accepts(q)) {
      _error =
          'Legacy amount: ${q.format()}. Enter a compatible amount or leave it explicitly unknown. No conversion has been assumed.';
    }
  }

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final floor = now.subtract(const Duration(days: 365));
    final current = _bestBefore;
    final first = (current != null && current.isBefore(floor))
        ? current
        : floor;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: first,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) {
      setState(
        () => _bestBefore = DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _save() async {
    Quantity? quantity;
    final text = _quantity.text.trim();
    if (_level != StockLevel.out && text.isNotEmpty) {
      try {
        quantity = Quantity.parse(text, _unit);
      } on FormatException catch (error) {
        setState(() => _error = error.message);
        return;
      }
    }

    final saved = await ref
        .read(pantryProvider.notifier)
        .set(
          PantryItem(
            productId: widget.product.id,
            level: _level,
            quantity: quantity,
            confirmedAt: DateTime.now(),
            source: PantrySource.manual,
            bestBefore: _level == StockLevel.out ? null : _bestBefore,
          ),
        );
    if (!mounted) return;
    if (!saved) {
      setState(() => _error = 'Not saved yet. Use Retry in the save banner.');
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final existing = ref.read(pantryProvider)[widget.product.id];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.product.name, style: textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Only record what you have actually checked. Saving confirms it '
            'as of today.',
          ),
          const SizedBox(height: 16),
          SegmentedButton<StockLevel>(
            segments: [
              for (final l in StockLevel.values)
                ButtonSegment(value: l, label: Text(l.label)),
            ],
            selected: {_level},
            onSelectionChanged: (s) => setState(() => _level = s.first),
          ),
          if (_level != StockLevel.out) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount (optional)',
                helperText:
                    'Leave empty if you do not know. An unknown amount is '
                    'never counted as zero.',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final u in widget.product.units)
                  ChoiceChip(
                    label: Text(u.label),
                    selected: u == _unit,
                    onSelected: (_) => setState(() {
                      if (_quantity.text.trim().isNotEmpty) {
                        try {
                          _quantity.text = Quantity.parse(
                            _quantity.text,
                            _unit,
                          ).numberIn(u);
                        } on FormatException {
                          _error = 'Review the amount after changing units.';
                        }
                      }
                      _unit = u;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _bestBefore == null
                        ? 'No best-before date'
                        : 'Best before ${formatDate(_bestBefore!)}',
                  ),
                ),
                TextButton(
                  onPressed: _pickDate,
                  child: Text(_bestBefore == null ? 'Set date' : 'Change'),
                ),
                if (_bestBefore != null)
                  TextButton(
                    onPressed: () => setState(() => _bestBefore = null),
                    child: const Text('Clear'),
                  ),
              ],
            ),
            Text(
              'A date you enter yourself. Taghra never guesses expiry. Safe '
              'storage depends on the label and how you keep the product.',
              style: textTheme.bodySmall,
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
          if (existing != null)
            Center(
              child: TextButton(
                onPressed: () {
                  ref.read(pantryProvider.notifier).remove(widget.product.id);
                  Navigator.of(context).pop();
                },
                child: const Text('Remove from pantry (stock becomes unknown)'),
              ),
            ),
        ],
      ),
    );
  }
}
