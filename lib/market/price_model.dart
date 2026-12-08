import 'dart:math';

/// Generates the next traded price for a stock.
///
/// A mean-reverting random walk: each tick applies a small Gaussian shock
/// plus a gentle pull back toward the previous close, so prices wander
/// realistically without drifting off over a long session. Results are
/// snapped to the NSE tick size (₹0.05) and held inside a ±10% circuit band.
///
/// Randomness uses doubles, but the output is always a whole number of paise;
/// no floating point value ever reaches money arithmetic.
class RandomWalkPriceModel {
  RandomWalkPriceModel({
    Random? random,
    this.volatilityPerTick = 0.0004,
    this.meanReversion = 0.002,
    this.tickSizePaise = 5,
    this.circuitBps = 1000,
  }) : _random = random ?? Random();

  final Random _random;

  /// Standard deviation of the per-tick return (0.0004 = 4 bps).
  final double volatilityPerTick;

  /// Fraction of the distance to the reference price recovered per tick.
  final double meanReversion;

  final int tickSizePaise;

  /// Maximum distance from the reference price, in basis points.
  final int circuitBps;

  int nextPaise(int currentPaise, int referencePaise) {
    final deviation = (currentPaise - referencePaise) / referencePaise;
    final ret = _gaussian() * volatilityPerTick - meanReversion * deviation;
    final raw = currentPaise * (1 + ret);

    var next = (raw / tickSizePaise).round() * tickSizePaise;
    final band =
        referencePaise * circuitBps ~/ 10000 ~/ tickSizePaise * tickSizePaise;
    next = next.clamp(referencePaise - band, referencePaise + band);
    return max(next, tickSizePaise);
  }

  /// Standard normal sample (Box–Muller).
  double _gaussian() {
    final u1 = 1.0 - _random.nextDouble(); // (0, 1], avoids log(0)
    final u2 = _random.nextDouble();
    return sqrt(-2 * log(u1)) * cos(2 * pi * u2);
  }
}
