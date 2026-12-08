import 'package:flutter/foundation.dart';

/// An amount of Indian Rupees stored as an exact integer number of paise.
///
/// All money in the app flows through this type. Floating point is never used
/// for amounts, so `qty × price`, sums of holdings and wallet debits are exact
/// and no drift can accumulate or become visible to the user.
@immutable
class Money implements Comparable<Money> {
  const Money(this.paise);

  /// Whole rupees, e.g. `Money.rupees(500)` is ₹500.00.
  const Money.rupees(int rupees) : paise = rupees * 100;

  static const Money zero = Money(0);

  /// Parses a plain decimal string such as `"1285.4"` or `"-0.05"` exactly,
  /// without going through `double`. Returns null for anything else.
  static Money? tryParse(String input) {
    final match = RegExp(r'^(-)?(\d+)(?:\.(\d{1,2}))?$')
        .firstMatch(input.trim());
    if (match == null) return null;
    final rupees = int.parse(match.group(2)!);
    final fraction = (match.group(3) ?? '').padRight(2, '0');
    final paise = rupees * 100 + int.parse(fraction);
    return Money(match.group(1) == null ? paise : -paise);
  }

  final int paise;

  bool get isNegative => paise < 0;
  bool get isPositive => paise > 0;
  bool get isZero => paise == 0;

  Money operator +(Money other) => Money(paise + other.paise);
  Money operator -(Money other) => Money(paise - other.paise);
  Money operator -() => Money(-paise);

  /// Multiplies by a whole quantity (e.g. shares). Exact.
  Money operator *(int quantity) => Money(paise * quantity);

  bool operator <(Money other) => paise < other.paise;
  bool operator <=(Money other) => paise <= other.paise;
  bool operator >(Money other) => paise > other.paise;
  bool operator >=(Money other) => paise >= other.paise;

  /// Divides by a whole number, rounding half away from zero to the nearest
  /// paisa. Used only for display values such as average cost.
  Money divideRounded(int divisor) => Money(divRoundHalfAway(paise, divisor));

  /// `this × numerator / denominator`, rounded to the nearest paisa.
  /// Used to scale a cost basis when part of a holding is sold.
  Money scale(int numerator, int denominator) =>
      Money(divRoundHalfAway(paise * numerator, denominator));

  @override
  int compareTo(Money other) => paise.compareTo(other.paise);

  @override
  bool operator ==(Object other) => other is Money && other.paise == paise;

  @override
  int get hashCode => paise.hashCode;

  /// Indian-grouped rupee string, e.g. `₹12,34,567.80`.
  ///
  /// With [signed] a leading `+` is added to positive amounts, which is the
  /// convention for changes and P&L.
  String format({bool signed = false, bool symbol = true}) {
    final abs = paise.abs();
    final rupees = groupIndian(abs ~/ 100);
    final fraction = (abs % 100).toString().padLeft(2, '0');
    final sign = paise < 0 ? '-' : (signed && paise > 0 ? '+' : '');
    return '$sign${symbol ? '₹' : ''}$rupees.$fraction';
  }

  /// Plain decimal without symbol or grouping, e.g. `1285.40`. Round-trips
  /// through [tryParse].
  String toPlainString() {
    final abs = paise.abs();
    final fraction = (abs % 100).toString().padLeft(2, '0');
    return '${paise < 0 ? '-' : ''}${abs ~/ 100}.$fraction';
  }

  @override
  String toString() => format();
}

/// Integer division rounding half away from zero.
int divRoundHalfAway(int numerator, int denominator) {
  if (denominator == 0) {
    throw ArgumentError.value(denominator, 'denominator', 'must not be zero');
  }
  final quotient = numerator ~/ denominator;
  final remainder = numerator.remainder(denominator);
  if (remainder.abs() * 2 >= denominator.abs()) {
    final negative = (numerator < 0) != (denominator < 0);
    return negative ? quotient - 1 : quotient + 1;
  }
  return quotient;
}

/// Groups digits the Indian way: 1234567 → `12,34,567`.
String groupIndian(int value) {
  assert(value >= 0, 'groupIndian expects a non-negative value');
  final digits = value.toString();
  if (digits.length <= 3) return digits;
  final head = digits.substring(0, digits.length - 3);
  final tail = digits.substring(digits.length - 3);
  final buffer = StringBuffer();
  final firstGroup = head.length % 2;
  if (firstGroup == 1) buffer.write(head[0]);
  for (var i = firstGroup; i < head.length; i += 2) {
    if (buffer.isNotEmpty) buffer.write(',');
    buffer.write(head.substring(i, i + 2));
  }
  return '$buffer,$tail';
}
