import '../core/money.dart';
import 'units.dart';

/// A price for a known pack size, e.g. 3.50 MAD for a 70 g can,
/// or 12.00 MAD for 1 kg of loose tomatoes.
class PackPrice {
  PackPrice({
    required this.price,
    required this.packSize,
    this.wholePacks = false,
  }) {
    if (packSize.amount <= 0 || price.isNegative) {
      throw const FormatException('Invalid price quantity');
    }
  }

  final Money price;
  final Quantity packSize;

  /// Null on legacy observations whose sale basis has not been reviewed.
  final bool? wholePacks;

  Quantity purchaseQuantityFor(Quantity wanted) {
    if (wanted.dimension != packSize.dimension) {
      throw IncompatibleUnitsException(wanted.dimension, packSize.dimension);
    }
    if (wholePacks != true) return wanted;
    final units = BigInt.from(wanted.amount);
    final size = BigInt.from(packSize.amount);
    final amount = ((units + size - BigInt.one) ~/ size) * size;
    if (!amount.isValidInt) {
      throw const FormatException('Purchase quantity is too large');
    }
    return Quantity.base(amount.toInt(), wanted.dimension);
  }

  /// Cost of [wanted], proportional to this pack price, rounded to the
  /// nearest centime. Throws if the dimensions differ (e.g. grams vs bulbs).
  Money costFor(Quantity wanted) {
    if (wanted.dimension != packSize.dimension) {
      throw IncompatibleUnitsException(wanted.dimension, packSize.dimension);
    }
    return _proportional(purchaseQuantityFor(wanted));
  }

  Money _proportional(Quantity quantity) {
    final numerator =
        BigInt.from(price.centimes) * BigInt.from(quantity.amount);
    final denominator = BigInt.from(packSize.amount);
    return Money.exact((numerator + denominator ~/ BigInt.two) ~/ denominator);
  }

  /// Price per one [unit], e.g. per kg, for comparing different pack sizes.
  Money pricePer(Unit unit) {
    if (unit.dimension != packSize.dimension) {
      throw IncompatibleUnitsException(unit.dimension, packSize.dimension);
    }
    return _proportional(Quantity.of(1, unit));
  }
}
