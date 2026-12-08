import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/money.dart';
import 'price_model.dart';
import 'quote.dart';
import 'quote_store.dart';

/// A source of live ticks that writes into a [QuoteStore].
///
/// The app depends only on this interface, so the mock below could be swapped
/// for a WebSocket feed without touching any screen.
abstract class MarketFeed implements Listenable {
  bool get isRunning;
  double get ticksPerSecondPerStock;
  set ticksPerSecondPerStock(double value);

  /// Ticks generated since the feed was created.
  int get totalTicks;

  void start();
  void stop();
  void dispose();
}

/// Simulated exchange feed.
///
/// **Generation vs. delivery.** Ticks are *generated* at the configured rate
/// (Poisson-like: each tick picks a random stock), but *delivered* in batches
/// on a ~60 Hz clock. Several ticks for the same stock inside one batch are
/// coalesced to the latest. This keeps the UI cost bounded by the frame rate
/// rather than the tick rate: at 50 ticks/s per stock (500/s overall) the UI
/// still does at most one rebuild per affected row per frame.
class MockMarketFeed extends ChangeNotifier implements MarketFeed {
  MockMarketFeed({
    required QuoteStore store,
    RandomWalkPriceModel? model,
    Random? random,
    double? ticksPerSecondPerStock,
    this.deliveryInterval = const Duration(milliseconds: 16),
  }) : _store = store,
       _model = model ?? RandomWalkPriceModel(random: random),
       _random = random ?? Random(),
       _symbols = store.symbols.toList(growable: false),
       _rate = _clampRate(
         ticksPerSecondPerStock ?? defaultTicksPerSecondPerStock,
       );

  /// Default rate; override with `--dart-define=TICKS_PER_SEC=10`.
  static final double defaultTicksPerSecondPerStock =
      double.tryParse(const String.fromEnvironment('TICKS_PER_SEC')) ?? 2;

  static const double minRate = 0.2;
  static const double maxRate = 50;

  /// Longest wall-clock gap honoured in one step. A longer gap (app paused,
  /// debugger break, long frame) is not "caught up" with a burst of ticks.
  static const Duration maxCatchUp = Duration(milliseconds: 250);

  final QuoteStore _store;
  final RandomWalkPriceModel _model;
  final Random _random;
  final List<String> _symbols;
  final Duration deliveryInterval;

  double _rate;
  double _tickBudget = 0;
  int _totalTicks = 0;
  Timer? _timer;
  final Stopwatch _clock = Stopwatch();
  Duration _lastStep = Duration.zero;

  @override
  bool get isRunning => _timer != null;

  @override
  double get ticksPerSecondPerStock => _rate;

  @override
  set ticksPerSecondPerStock(double value) {
    final clamped = _clampRate(value);
    if (clamped == _rate) return;
    _rate = clamped;
    notifyListeners();
  }

  @override
  int get totalTicks => _totalTicks;

  @override
  void start() {
    if (isRunning) return;
    _clock
      ..reset()
      ..start();
    _lastStep = Duration.zero;
    _tickBudget = 0;
    _timer = Timer.periodic(deliveryInterval, (_) => _onClock());
    notifyListeners();
  }

  @override
  void stop() {
    if (!isRunning) return;
    _timer!.cancel();
    _timer = null;
    _clock.stop();
    notifyListeners();
  }

  void _onClock() {
    final now = _clock.elapsed;
    final elapsed = now - _lastStep;
    _lastStep = now;
    advance(elapsed);
  }

  /// Generates and publishes the ticks due over [elapsed]. Called by the
  /// internal clock; exposed so tests can drive the feed deterministically.
  @visibleForTesting
  void advance(Duration elapsed) {
    if (_symbols.isEmpty) return;
    final step = elapsed > maxCatchUp ? maxCatchUp : elapsed;
    _tickBudget += step.inMicroseconds / 1e6 * _rate * _symbols.length;
    final count = _tickBudget.floor();
    if (count == 0) return;
    _tickBudget -= count;

    final batch = <String, Quote>{};
    for (var i = 0; i < count; i++) {
      final symbol = _symbols[_random.nextInt(_symbols.length)];
      final current = batch[symbol] ?? _store.latest(symbol);
      final price = _model.nextPaise(
        current.ltp.paise,
        current.previousClose.paise,
      );
      final next = current.tick(Money(price));
      // Keep the flash direction of the *batch* relative to what is on
      // screen, not relative to an intermediate tick nobody saw.
      final shown = _store.latest(symbol);
      batch[symbol] = Quote(
        symbol: symbol,
        ltp: next.ltp,
        previousClose: next.previousClose,
        move: shown.tick(next.ltp).move,
        sequence: next.sequence,
      );
    }
    _totalTicks += count;
    _store.publish(batch.values);
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  static double _clampRate(double value) =>
      value.isNaN ? minRate : value.clamp(minRate, maxRate).toDouble();
}
