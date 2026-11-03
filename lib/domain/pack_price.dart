import '../core/money.dart';
import 'units.dart';

/// A price for a known pack size, e.g. 3.50 MAD for a 70 g can,
/// or 12.00 MAD for 1 kg of loose tomatoes.
class PackPrice {
  PackPrice({required this.price, required this.packSize})
    : assert(packSize.amount > 0);

  final Money price;
  final Quantity packSize;

  /// Cost of [wanted], proportional to this pack price, rounded to the
  /// nearest centime. Throws if the dimensions differ (e.g. grams vs bulbs).
  Money costFor(Quantity wanted) {
    if (wanted.dimension != packSize.dimension) {
      throw IncompatibleUnitsException(wanted.dimension, packSize.dimension);
    }
    return Money.centimes(
      roundedDivide(price.centimes * wanted.amount, packSize.amount),
    );
  }

  /// Price per one [unit], e.g. per kg, for comparing different pack sizes.
  Money pricePer(Unit unit) => costFor(Quantity.of(1, unit));
}
