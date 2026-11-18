/// Integer division rounded half up. Only for n >= 0 and d > 0.
int roundedDivide(int n, int d) {
  assert(n >= 0 && d > 0);
  final whole = n ~/ d;
  return whole + (n % d >= d - d ~/ 2 ? 1 : 0);
}

/// An amount of MAD stored as whole centimes. No floating point.
class Money implements Comparable<Money> {
  const Money.centimes(this.centimes);

  static const zero = Money.centimes(0);

  /// Parses "12", "12.5", "12.50" or "12,50". Throws FormatException otherwise.
  factory Money.parse(String input) {
    final s = input.trim().replaceAll(',', '.');
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(s);
    if (match == null) throw FormatException('Invalid amount: "$input"');
    final whole = BigInt.parse(match.group(1)!);
    final frac = (match.group(2) ?? '').padRight(2, '0');
    return Money.exact(whole * BigInt.from(100) + BigInt.parse(frac));
  }

  factory Money.exact(BigInt value) {
    if (!value.isValidInt) throw const FormatException('Amount is too large');
    return Money.centimes(value.toInt());
  }

  static Money? sumExact(Iterable<Money> values) {
    var sum = BigInt.zero;
    for (final value in values) {
      sum += BigInt.from(value.centimes);
    }
    return sum.isValidInt ? Money.exact(sum) : null;
  }

  final int centimes;

  bool get isNegative => centimes < 0;

  Money operator +(Money other) => Money.centimes(centimes + other.centimes);
  Money operator -(Money other) => Money.centimes(centimes - other.centimes);
  Money operator *(int factor) => Money.centimes(centimes * factor);

  bool operator <(Money other) => centimes < other.centimes;
  bool operator >(Money other) => centimes > other.centimes;

  @override
  int compareTo(Money other) => centimes.compareTo(other.centimes);

  @override
  bool operator ==(Object other) =>
      other is Money && other.centimes == centimes;

  @override
  int get hashCode => centimes.hashCode;

  @override
  String toString() {
    final abs = centimes.abs();
    final sign = centimes < 0 ? '-' : '';
    final frac = (abs % 100).toString().padLeft(2, '0');
    return '$sign${abs ~/ 100}.$frac MAD';
  }
}
