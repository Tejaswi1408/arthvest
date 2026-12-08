import 'package:flutter/foundation.dart';

import 'money.dart';

/// A percentage held as integer basis points (1 bp = 0.01%).
///
/// Computed from exact paise values with integer arithmetic, so the shown
/// percentage is deterministic and consistent everywhere it appears.
@immutable
class Percent implements Comparable<Percent> {
  const Percent.bps(this.bps);

  static const Percent zero = Percent.bps(0);

  /// `part / whole` as a percentage, rounded to 0.01%. Zero when [whole] is 0.
  factory Percent.ratio(Money part, Money whole) {
    if (whole.isZero) return zero;
    return Percent.bps(divRoundHalfAway(part.paise * 10000, whole.paise));
  }

  final int bps;

  bool get isNegative => bps < 0;
  bool get isPositive => bps > 0;

  @override
  int compareTo(Percent other) => bps.compareTo(other.bps);

  @override
  bool operator ==(Object other) => other is Percent && other.bps == bps;

  @override
  int get hashCode => bps.hashCode;

  /// e.g. `+1.25%`, `-0.40%`, `0.00%`.
  String format({bool signed = true}) {
    final abs = bps.abs();
    final body = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}%';
    if (bps < 0) return '-$body';
    if (signed && bps > 0) return '+$body';
    return body;
  }

  @override
  String toString() => format();
}
