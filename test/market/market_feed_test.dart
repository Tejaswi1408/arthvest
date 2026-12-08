import 'dart:math';

import 'package:arthvest/core/stocks.dart';
import 'package:arthvest/market/market_feed.dart';
import 'package:arthvest/market/price_model.dart';
import 'package:arthvest/market/quote.dart';
import 'package:arthvest/market/quote_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late QuoteStore store;
  late MockMarketFeed feed;

  setUp(() {
    store = QuoteStore.fromCatalog();
    feed = MockMarketFeed(
      store: store,
      random: Random(42),
      ticksPerSecondPerStock: 5,
    );
  });

  tearDown(() {
    feed.dispose();
    store.dispose();
  });

  test('generates ticks at the configured rate', () {
    // 5 ticks/s × 10 stocks × 2 s = 100 ticks, delivered in 16 ms steps.
    for (var i = 0; i < 125; i++) {
      feed.advance(const Duration(milliseconds: 16));
    }
    expect(feed.totalTicks, 100);
  });

  test('publishes one batch per step and only touches ticked symbols', () {
    var batches = 0;
    final notified = <String>{};
    store.batches.addListener(() => batches++);
    for (final symbol in store.symbols) {
      store.watch(symbol).addListener(() => notified.add(symbol));
    }

    // 5 × 10 × 0.02 s = exactly one tick.
    feed.advance(const Duration(milliseconds: 20));

    expect(batches, 1);
    expect(notified, hasLength(1));
  });

  test('does not burst-catch-up after a long pause', () {
    feed.advance(const Duration(seconds: 30));
    // Capped at maxCatchUp (250 ms): 5 × 10 × 0.25 = 12.5 → 12 ticks.
    expect(feed.totalTicks, 12);
  });

  test('stress: 50 ticks/s per stock stays bounded per batch', () {
    feed.ticksPerSecondPerStock = 50;
    var maxUpdatesPerBatch = 0;
    var updatesThisBatch = 0;
    for (final symbol in store.symbols) {
      store.watch(symbol).addListener(() => updatesThisBatch++);
    }
    store.batches.addListener(() {
      maxUpdatesPerBatch = max(maxUpdatesPerBatch, updatesThisBatch);
      updatesThisBatch = 0;
    });

    for (var i = 0; i < 60; i++) {
      feed.advance(const Duration(milliseconds: 16));
    }

    expect(feed.totalTicks, greaterThan(450));
    // Coalesced: never more than one notification per stock per batch.
    expect(maxUpdatesPerBatch, lessThanOrEqualTo(StockCatalog.all.length));
  });

  test('flash direction is relative to the price on screen', () {
    feed.ticksPerSecondPerStock = 50;
    final before = {for (final s in store.symbols) s: store.latest(s)};
    feed.advance(const Duration(milliseconds: 100));
    for (final symbol in store.symbols) {
      final after = store.latest(symbol);
      if (after.sequence == before[symbol]!.sequence) continue;
      final expected = after.ltp > before[symbol]!.ltp
          ? PriceMove.up
          : after.ltp < before[symbol]!.ltp
          ? PriceMove.down
          : PriceMove.flat;
      expect(after.move, expected, reason: symbol);
    }
  });

  test('rate is clamped to sane bounds', () {
    feed.ticksPerSecondPerStock = 10000;
    expect(feed.ticksPerSecondPerStock, MockMarketFeed.maxRate);
    feed.ticksPerSecondPerStock = -1;
    expect(feed.ticksPerSecondPerStock, MockMarketFeed.minRate);
  });

  group('RandomWalkPriceModel', () {
    test('stays on tick size and inside circuit band', () {
      final model = RandomWalkPriceModel(
        random: Random(7),
        volatilityPerTick: 0.05,
      );
      const reference = 128540;
      var price = reference;
      for (var i = 0; i < 10000; i++) {
        price = model.nextPaise(price, reference);
        expect(price % 5, 0);
        expect(price, inInclusiveRange(reference * 0.9, reference * 1.1));
      }
    });
  });
}
