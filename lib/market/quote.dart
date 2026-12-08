import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../core/percent.dart';

/// Direction of the most recent tick relative to the one before it.
enum PriceMove { up, down, flat }

/// A point-in-time snapshot of one instrument's price.
@immutable
class Quote {
  const Quote({
    required this.symbol,
    required this.ltp,
    required this.previousClose,
    this.move = PriceMove.flat,
    this.sequence = 0,
  });

  final String symbol;

  /// Last traded price.
  final Money ltp;
  final Money previousClose;

  /// Direction of the last tick, used for the green/red flash.
  final PriceMove move;

  /// Increments on every tick for this symbol. Lets widgets tell a new tick
  /// apart from a rebuild with the same data.
  final int sequence;

  Money get change => ltp - previousClose;
  Percent get changePercent => Percent.ratio(change, previousClose);

  /// The quote after a trade at [price].
  Quote tick(Money price) => Quote(
    symbol: symbol,
    ltp: price,
    previousClose: previousClose,
    move: price > ltp
        ? PriceMove.up
        : price < ltp
        ? PriceMove.down
        : PriceMove.flat,
    sequence: sequence + 1,
  );

  @override
  String toString() => 'Quote($symbol ${ltp.toPlainString()} #$sequence)';
}
