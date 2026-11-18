import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_id.dart';
import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../domain/cart_item.dart';
import '../../domain/pack_price.dart';
import '../../domain/price_observation.dart';
import '../../domain/product.dart';
import '../../domain/profile.dart';
import '../../domain/units.dart';
import 'budget_providers.dart';

Future<void> showPriceEntrySheet(
  BuildContext context,
  Product product, [
  CartItem? item,
]) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => PriceEntrySheet(product: product, item: item),
);

class PriceEntrySheet extends ConsumerStatefulWidget {
  const PriceEntrySheet({super.key, required this.product, this.item});

  final Product product;
  final CartItem? item;

  @override
  ConsumerState<PriceEntrySheet> createState() => _PriceEntrySheetState();
}

class _PriceEntrySheetState extends ConsumerState<PriceEntrySheet> {
  final _price = TextEditingController();
  final _amount = TextEditingController(text: '1');
  final _store = TextEditingController();
  late final TextEditingController _city;
  late Unit _unit;
  late DateTime _observedAt;
  late bool _wholePacks;
  late bool _useCity;
  ShoppingSource? _source;
  String? _error;
  bool _saving = false;

  bool get _sealed => widget.product.form == ProductForm.sealedPack;

  @override
  void initState() {
    super.initState();
    _wholePacks = _sealed;
    _city = TextEditingController(text: ref.read(priceCityProvider) ?? '');
    _useCity = _city.text.isEmpty;
    _observedAt = ref.read(planningClockProvider)();
    _unit = switch (widget.product.dimension) {
      Dimension.mass => Unit.kg,
      Dimension.volume => Unit.l,
      _ => widget.product.defaultUnit,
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

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final price = Money.parse(_price.text);
      if (price.centimes <= 0) {
        throw const FormatException('Enter a positive price');
      }
      final item = widget.item;
      if (item != null && !widget.product.accepts(item.quantity)) {
        throw const FormatException(
          'Review this product unit in the cart first.',
        );
      }
      final size = Quantity.parse(_amount.text, _unit);
      final city = _city.text.trim();
      if (city.isEmpty) {
        throw const FormatException('Enter the city where you saw this price');
      }
      final store = _store.text.trim();
      final saved = await ref
          .read(priceObservationsProvider.notifier)
          .add(
            PriceObservation(
              id: newLocalId(),
              productId: widget.product.id,
              price: PackPrice(
                price: price,
                packSize: size,
                wholePacks: _wholePacks,
              ),
              store: store.isEmpty ? 'Store not given' : store,
              city: city,
              observedAt: _observedAt,
              source: PriceSource.user,
              verification: VerificationStatus.userConfirmed,
              confidence: store.isEmpty
                  ? PriceConfidence.low
                  : PriceConfidence.medium,
              observedUnit: _unit,
              shoppingSource: _source,
            ),
            useCityForBudget: _useCity,
          );
      if (!mounted) return;
      if (saved) {
        Navigator.of(context).pop();
        return;
      }
      _error = 'Use Retry in the save banner.';
    } on FormatException catch (error) {
      _error = error.message;
    } on StorageFailure catch (error) {
      _error = error.toString();
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _pickDate() async {
    final today = ref.read(planningClockProvider)();
    final chosen = await showDatePicker(
      context: context,
      initialDate: _observedAt,
      firstDate: DateTime(1),
      lastDate: today,
    );
    if (mounted && chosen != null) setState(() => _observedAt = chosen);
  }

  void _changeUnit(Unit unit) {
    setState(() {
      try {
        _amount.text = Quantity.parse(_amount.text, _unit).numberIn(unit);
      } on FormatException {
        _error = 'Review the price quantity after changing units.';
      }
      _unit = unit;
    });
  }

  PriceObservation? _previousQuote() {
    final city = normalizeText(ref.watch(priceCityProvider) ?? '');
    final now = ref.watch(planningClockProvider)();
    final quotes =
        ref
            .watch(priceObservationsProvider)
            .where(
              (quote) =>
                  quote.hasValidMetadata &&
                  quote.fitsProduct(widget.product) &&
                  !quote.observedAt.isAfter(now) &&
                  (city.isEmpty || normalizeText(quote.city) == city),
            )
            .toList()
          ..sort((a, b) => b.observedAt.compareTo(a.observedAt));
    return quotes.firstOrNull;
  }

  void _reuseDetails(PriceObservation previous) {
    setState(() {
      _unit = previous.observedUnit ?? _unit;
      _amount.text = previous.price.packSize.numberIn(_unit);
      _city.text = previous.city;
      _store.text = previous.store == 'Store not given' ? '' : previous.store;
      _source = previous.shoppingSource;
      _wholePacks = previous.price.wholePacks ?? _wholePacks;
    });
  }

  @override
  Widget build(BuildContext context) {
    final previous = _previousQuote();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Price for ${widget.product.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Record a price you saw. A named store helps confirm the offer for your budget.',
          ),
          if (previous != null) ...[
            Text(
              'Saved quote on ${formatDate(previous.observedAt)} · ${previous.price.price} for ${previous.referenceQuantity} at ${previous.store}, ${previous.city}. ${previous.provenance}.',
            ),
            TextButton(
              onPressed: () => _reuseDetails(previous),
              child: const Text('Reuse shop and unit details'),
            ),
          ],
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
            key: const Key('price-quantity'),
            controller: _amount,
            readOnly: _sealed,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _sealed
                  ? 'Price for one whole pack'
                  : 'This price is for how much?',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final unit in widget.product.units)
                ChoiceChip(
                  label: Text(unit.label),
                  selected: unit == _unit,
                  onSelected: (_) => _changeUnit(unit),
                ),
            ],
          ),
          if (!_sealed)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _wholePacks,
              title: const Text('This is one sealed pack; buy whole packs'),
              subtitle: const Text(
                'Turn on when the shop sells this amount as an indivisible pack.',
              ),
              onChanged: (value) => setState(() => _wholePacks = value),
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
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _useCity,
            title: const Text('Use this city for my budget'),
            onChanged: (value) => setState(() => _useCity = value ?? false),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: const Text('Observation date'),
            subtitle: Text(
              MaterialLocalizations.of(context).formatShortDate(_observedAt),
            ),
            onTap: _pickDate,
          ),
          DropdownButtonFormField<ShoppingSource>(
            key: ValueKey(_source),
            initialValue: _source,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Shopping source'),
            hint: const Text('Unspecified'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Unspecified')),
              for (final source in ShoppingSource.values)
                DropdownMenuItem(value: source, child: Text(source.label)),
            ],
            onChanged: (value) => setState(() => _source = value),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save price'),
            ),
          ),
        ],
      ),
    );
  }
}
