/// Units only convert within the same dimension.
/// Loaf, pack, bunch, bulb and sachet are separate dimensions on purpose:
/// they never convert to grams or to each other.
enum Dimension { mass, volume, each, loaf, pack, bunch, bulb, sachet }

enum Unit {
  g('g', Dimension.mass, 1),
  kg('kg', Dimension.mass, 1000),
  ml('ml', Dimension.volume, 1),
  l('L', Dimension.volume, 1000),
  each('each', Dimension.each, 1),
  loaf('loaf', Dimension.loaf, 1),
  pack('pack', Dimension.pack, 1),
  bunch('bunch', Dimension.bunch, 1),
  bulb('bulb', Dimension.bulb, 1),
  sachet('sachet', Dimension.sachet, 1);

  const Unit(this.label, this.dimension, this.toBase);

  final String label;
  final Dimension dimension;

  /// How many base units (g, ml or pieces) one of this unit contains.
  final int toBase;
}

class IncompatibleUnitsException implements Exception {
  IncompatibleUnitsException(this.a, this.b);
  final Dimension a;
  final Dimension b;

  @override
  String toString() => 'Cannot combine or convert ${a.name} with ${b.name}';
}

/// A non-negative amount stored as an integer in base units.
class Quantity implements Comparable<Quantity> {
  const Quantity.base(this.amount, this.dimension) : assert(amount >= 0);

  /// Example: Quantity.of(1.5, Unit.kg) is 1500 g.
  factory Quantity.of(num value, Unit unit) {
    if (!value.isFinite ||
        value < 0 ||
        (unit.dimension != Dimension.mass &&
            unit.dimension != Dimension.volume &&
            value != value.round())) {
      throw const FormatException(
        'Enter a valid whole count or measurable amount',
      );
    }
    return Quantity.base((value * unit.toBase).round(), unit.dimension);
  }

  /// Exact decimal parsing. No fractional pieces/packs or silent base-unit rounding.
  factory Quantity.parse(String input, Unit unit) {
    final match = RegExp(r'^(\d+)(?:[.,](\d{1,6}))?$').firstMatch(input.trim());
    if (match == null) throw const FormatException('Enter a positive quantity');
    final fraction = match.group(2) ?? '';
    final denominator = BigInt.from(_power10(fraction.length));
    final numerator =
        BigInt.parse(match.group(1)!) * denominator +
        (fraction.isEmpty ? BigInt.zero : BigInt.parse(fraction));
    final base = numerator * BigInt.from(unit.toBase);
    if (base <= BigInt.zero ||
        base % denominator != BigInt.zero ||
        base ~/ denominator > BigInt.from(1000000000000)) {
      throw const FormatException(
        'Use whole packs/items or an exact amount in g/ml',
      );
    }
    return Quantity.base((base ~/ denominator).toInt(), unit.dimension);
  }

  static int _power10(int digits) {
    var result = 1;
    for (var i = 0; i < digits; i++) {
      result *= 10;
    }
    return result;
  }

  final int amount;
  final Dimension dimension;

  Quantity operator +(Quantity other) {
    _requireSame(other.dimension);
    return Quantity.base(amount + other.amount, dimension);
  }

  /// Subtracts but never goes below zero (for pantry deductions).
  Quantity minusFloorZero(Quantity other) {
    _requireSame(other.dimension);
    final result = amount - other.amount;
    return Quantity.base(result < 0 ? 0 : result, dimension);
  }

  /// Display-only conversion. Never use the result for totals.
  double convertTo(Unit unit) {
    _requireSame(unit.dimension);
    return amount / unit.toBase;
  }

  /// "1.5 kg", "900 g", "12 each".
  String format({Unit? unit}) =>
      '${numberIn(unit ?? _displayUnit)} ${(unit ?? _displayUnit).label}';

  String numberIn(Unit unit) {
    _requireSame(unit.dimension);
    final whole = amount ~/ unit.toBase;
    final remainder = amount % unit.toBase;
    if (remainder == 0) return '$whole';
    final fraction = remainder
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '$whole.$fraction';
  }

  Unit get _displayUnit {
    if (dimension == Dimension.mass) return amount >= 1000 ? Unit.kg : Unit.g;
    if (dimension == Dimension.volume) {
      return amount >= 1000 ? Unit.l : Unit.ml;
    }
    return Unit.values.firstWhere((u) => u.dimension == dimension);
  }

  void _requireSame(Dimension other) {
    if (other != dimension) throw IncompatibleUnitsException(dimension, other);
  }

  @override
  int compareTo(Quantity other) {
    _requireSame(other.dimension);
    return amount.compareTo(other.amount);
  }

  @override
  bool operator ==(Object other) =>
      other is Quantity &&
      other.amount == amount &&
      other.dimension == dimension;

  @override
  int get hashCode => Object.hash(amount, dimension);

  @override
  String toString() => format();
}
