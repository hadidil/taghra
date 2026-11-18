import 'package:flutter/material.dart';

import '../../domain/product.dart';
import '../../domain/units.dart';

typedef EnteredQuantity = ({Quantity quantity, Unit unit});

Future<EnteredQuantity?> showQuantityEditor(
  BuildContext context, {
  required Product product,
  Quantity? quantity,
  Unit? unit,
  String action = 'Use quantity',
}) => showDialog<EnteredQuantity>(
  context: context,
  builder: (_) => _QuantityDialog(
    product: product,
    initial: quantity,
    unit: unit,
    action: action,
  ),
);

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.product,
    required this.initial,
    required this.unit,
    required this.action,
  });

  final Product product;
  final Quantity? initial;
  final Unit? unit;
  final String action;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final TextEditingController _amount;
  late Unit _unit;
  String? _error;

  @override
  void initState() {
    super.initState();
    _unit = widget.unit?.dimension == widget.product.dimension
        ? widget.unit!
        : widget.product.defaultUnit;
    final initial = widget.initial;
    _amount = TextEditingController(
      text: initial?.dimension == _unit.dimension
          ? initial!.numberIn(_unit)
          : '',
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final value = Quantity.parse(_amount.text, _unit);
      Navigator.pop(context, (quantity: value, unit: _unit));
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  void _changeUnit(Unit next) {
    setState(() {
      if (_amount.text.trim().isNotEmpty) {
        try {
          _amount.text = Quantity.parse(_amount.text, _unit).numberIn(next);
        } on FormatException {
          _error = 'Check the amount for the selected unit.';
        }
      }
      _unit = next;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.product.name),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('quick-quantity-amount'),
          autofocus: true,
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Quantity',
            suffixText: _unit.label,
            errorText: _error,
          ),
        ),
        if (widget.product.units.length > 1)
          DropdownButtonFormField<Unit>(
            initialValue: _unit,
            decoration: const InputDecoration(labelText: 'Unit'),
            items: [
              for (final unit in widget.product.units)
                DropdownMenuItem(value: unit, child: Text(unit.label)),
            ],
            onChanged: (value) => _changeUnit(value!),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}
