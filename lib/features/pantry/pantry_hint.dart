import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../domain/cart_item.dart';
import '../../domain/pantry.dart';
import '../../domain/units.dart';
import '../cart/cart_provider.dart';
import 'pantry_providers.dart';

/// Explains what the pantry means for this cart item. It never changes
/// the cart by itself. The button applies an amount the person approves.
class PantryHint extends ConsumerWidget {
  const PantryHint({super.key, required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pantryItem = ref.watch(pantryProvider)[item.productId];
    if (pantryItem == null) return const SizedBox.shrink();

    final (text, offer) = _describe(pantryItem, DateTime.now());

    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: Theme.of(context).textTheme.bodySmall),
          if (offer != null)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: () => ref
                    .read(cartProvider.notifier)
                    .setQuantity(item.productId, offer),
                child: Text('Use ${offer.format()}'),
              ),
            ),
        ],
      ),
    );
  }

  (String, Quantity?) _describe(PantryItem p, DateTime now) {
    final use = p.use(now);
    if (use == PantryUse.outOfStock) {
      return ('Pantry: you marked this as out. Nothing is subtracted.', null);
    }
    if (use == PantryUse.lowStock) {
      return ('Pantry: you marked this as low. Nothing is subtracted.', null);
    }
    if (use == PantryUse.expired) {
      return (
        'Pantry: the best-before date you entered has passed. Nothing is '
            'subtracted.',
        null,
      );
    }
    if (use == PantryUse.stale) {
      return (
        'Pantry: confirmed ${agoText(p.confirmedAt, now)}. Re-confirm it in '
            'your pantry before it reduces this quantity.',
        null,
      );
    }
    if (use == PantryUse.amountUnknown) {
      return (
        'Pantry: you have it, but no amount is recorded, so nothing is '
            'subtracted. Decide whether you still need to buy it.',
        null,
      );
    }

    final stock = p.quantity!;
    final confirmed = 'confirmed ${agoText(p.confirmedAt, now)}';

    if (item.quantityEdited) {
      return (
        'Pantry: you have ${stock.format()} ($confirmed). You set this '
            'quantity yourself, so it is left as it is.',
        null,
      );
    }

    final low = item.rangeLow;
    final high = item.rangeHigh;
    if (low == null || high == null) {
      return (
        'Pantry: you have ${stock.format()} ($confirmed). There is no '
            'estimate to subtract from.',
        null,
      );
    }

    final a = pantryAdjustment(
      rangeLow: low,
      rangeHigh: high,
      pantry: p,
      now: now,
    );
    if (a == null) {
      return (
        'Pantry: recorded in a different kind of unit, so nothing is '
            'subtracted.',
        null,
      );
    }
    if (a.coversEstimate) {
      return (
        'Pantry: you have ${stock.format()} ($confirmed), which covers the '
            'estimate. You may not need to buy this. Nothing was removed.',
        null,
      );
    }
    if (a.coversLowEnd) {
      return (
        'Pantry: you have ${stock.format()} ($confirmed), which covers the '
            'low end. You may need up to ${a.netHigh.format()}.',
        null,
      );
    }

    final range = a.netLow == a.netHigh
        ? a.netLow.format()
        : '${a.netLow.format()} – ${a.netHigh.format()}';
    return (
      'Pantry: you have ${stock.format()} ($confirmed). After pantry, the '
          'estimate is $range.',
      a.netLow,
    );
  }
}
