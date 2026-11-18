import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/planning_clock.dart';
import '../../data/local_store.dart';
import '../../domain/cart_item.dart';
import '../../domain/pantry.dart';
import '../../domain/pantry_proposal.dart';
import '../../domain/units.dart';
import '../cart/cart_provider.dart';
import 'pantry_providers.dart';

class PantryHint extends ConsumerWidget {
  const PantryHint({super.key, required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stock = ref.watch(pantryProvider)[item.productId];
    final now = ref.watch(planningTimeProvider);
    final plan = planWithPantry(item: item, stock: stock, now: now);
    final target = plan.target;
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _description(plan, stock, now),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (target != null && stock != null)
            FilledButton.tonal(
              onPressed: () => _review(context, ref, stock, target),
              child: Text(
                target.amount == 0 ? 'Review removal' : 'Review deduction',
              ),
            ),
        ],
      ),
    );
  }

  String _description(PantryPlan plan, PantryItem? stock, DateTime now) {
    final adjustment = plan.adjustment;
    if (adjustment != null) {
      final amount = adjustment.stock.format();
      final confirmation = agoText(stock!.confirmedAt, now);
      final protection = item.quantityEdited
          ? ' Your cart quantity is set by you.'
          : '';
      if (adjustment.coversEstimate) {
        return 'Pantry: $amount confirmed $confirmation. This covers the full provisional estimate.$protection';
      }
      final low = adjustment.netLow.format();
      final high = adjustment.netHigh.format();
      final range = low == high ? high : '$low – $high';
      return 'Pantry: $amount confirmed $confirmation. Estimated amount to buy after stock: $range.$protection';
    }
    return switch (plan.use) {
      PantryUse.unrecorded =>
        'Pantry stock is unknown. No quantity can be deducted.',
      PantryUse.amountUnknown =>
        'Pantry amount is unknown. Confirm a quantity to see a deduction.',
      PantryUse.lowStock =>
        'Pantry is marked low. Confirm available stock to see a deduction.',
      PantryUse.outOfStock => 'Pantry is marked out.',
      PantryUse.stale =>
        'Pantry confirmation is out of date. Review the stock before using it.',
      PantryUse.expired => 'The recorded best-before date has passed. Review the stock before using it.',
      PantryUse.incompatible => 'Pantry stock uses an incompatible unit.',
      PantryUse.usable when item.quantityEdited =>
        'Pantry confirmed: ${stock!.quantity!.format()}. You control this cart quantity.',
      PantryUse.usable =>
        'Pantry confirmed: ${stock!.quantity!.format()}. A provisional estimate is needed to propose a deduction.',
    };
  }

  Future<void> _review(
    BuildContext context,
    WidgetRef ref,
    PantryItem stock,
    Quantity target,
  ) async {
    final remove = target.amount == 0;
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          remove ? 'Remove fully stocked item?' : 'Apply pantry deduction?',
        ),
        content: Text(
          remove
              ? 'Your confirmed stock covers the full estimate. Remove the ${item.quantityLabel} cart entry?'
              : 'Change the cart quantity from ${item.quantityLabel} to ${target.format(unit: item.displayUnit)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep current'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(remove ? 'Remove from cart' : 'Apply deduction'),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String message;
    try {
      final saved = await ref
          .read(cartProvider.notifier)
          .approvePantry(item, stock, target);
      message = saved
          ? (remove ? 'Item removed from cart.' : 'Cart quantity updated.')
          : 'Use Retry in the save banner.';
    } on FormatException catch (error) {
      message = error.message;
    } on StorageFailure catch (error) {
      message = error.toString();
    }
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
