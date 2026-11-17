import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../domain/cart_item.dart';
import '../../domain/pack_price.dart';
import '../../domain/price_observation.dart';
import '../../domain/product.dart';
import '../../domain/units.dart';
import 'budget_providers.dart';

Future<void> showPriceEntrySheet(
  BuildContext context,
  Product product,
  CartItem item,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PriceEntrySheet(product: product, item: item),
  );
}

class PriceEntrySheet extends ConsumerStatefulWidget {
  const PriceEntrySheet({super.key, required this.product, required this.item});

  final Product product;
  final CartItem item;

  @override
  ConsumerState<PriceEntrySheet> createState() => _PriceEntrySheetState();
}

class _PriceEntrySheetState extends ConsumerState<PriceEntrySheet> {
  final _price = TextEditingController();
  final _amount = TextEditingController(text: '1');
  final _store = TextEditingController();
  late final TextEditingController _city;
  late Unit _unit;
  String? _error;

  List<Unit> get _units => Unit.values
      .where((u) => u.dimension == widget.item.quantity.dimension)
      .toList();

  @override
  void initState() {
    super.initState();
    _city = TextEditingController(text: ref.read(priceCityProvider) ?? '');
    final dimension = widget.item.quantity.dimension;
    _unit = switch (dimension) {
      Dimension.mass => Unit.kg,
      Dimension.volume => Unit.l,
      _ => _units.first,
    };
  }

  @override
  void dispose() {
    _price.dispose();
    _amount.dispose();
    _store.dispose();
    _city.dispose();
    super.dispose();
  }

  Money? _parseMoney(String text) {
    try {
      return Money.parse(text);
    } on FormatException {
      return null;
    }
  }

  Future<void> _save() async {
    final price = _parseMoney(_price.text);
    if (price == null || price.centimes <= 0) {
      setState(() => _error = 'Enter a valid price, like 12.50');
      return;
    }
    final amount = double.tryParse(_amount.text.trim().replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the quantity this price is for, like 1');
      return;
    }
    final packSize = Quantity.of(amount, _unit);
    if (packSize.amount <= 0) {
      setState(() => _error = 'That quantity is too small');
      return;
    }
    final city = _city.text.trim();
    if (city.isEmpty) {
      setState(() => _error = 'Enter the city where you saw this price');
      return;
    }

    final store = _store.text.trim();
    final citySave = ref.read(priceCityProvider.notifier).set(city);
    final priceSave = ref
        .read(priceObservationsProvider.notifier)
        .add(
          PriceObservation(
            productId: widget.product.id,
            price: PackPrice(price: price, packSize: packSize),
            store: store.isEmpty ? 'Store not given' : store,
            city: city,
            observedAt: DateTime.now(),
            source: PriceSource.user,
            verification: VerificationStatus.userConfirmed,
          ),
        );
    final saved = await Future.wait([citySave, priceSave]);
    if (!mounted) return;
    if (saved.any((value) => !value)) {
      setState(() => _error = 'Not saved yet. Use Retry in the save banner.');
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Price for ${widget.product.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Only enter a price you actually saw. It is saved with today\'s '
            'date and counts as confirmed by you.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Price (MAD)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'This price is for how much?',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final u in _units)
                ChoiceChip(
                  label: Text(u.label),
                  selected: u == _unit,
                  onSelected: (_) => setState(() => _unit = u),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _store,
            decoration: const InputDecoration(
              labelText: 'Store or souk (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _city,
            decoration: const InputDecoration(
              labelText: 'City',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _save,
              child: const Text('Save price'),
            ),
          ),
        ],
      ),
    );
  }
}
