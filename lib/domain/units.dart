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
  factory Quantity.of(num value, Unit unit) =>
      Quantity.base((value * unit.toBase).round(), unit.dimension);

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
  String format() {
    final unit = _displayUnit;
    var s = (amount / unit.toBase).toStringAsFixed(2);
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return '$s ${unit.label}';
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
