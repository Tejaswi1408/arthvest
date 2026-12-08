import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../ui/theme.dart';
import '../market_feed.dart';

Future<void> showFeedSettings(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const FeedSettingsSheet(),
    );

/// Debug controls for the mock feed: tick rate (incl. stress levels),
/// pause/resume, and the measured delivery rate.
class FeedSettingsSheet extends StatefulWidget {
  const FeedSettingsSheet({super.key});

  static const List<double> presets = [0.5, 1, 2, 5, 10, 20, 50];

  @override
  State<FeedSettingsSheet> createState() => _FeedSettingsSheetState();
}

class _FeedSettingsSheetState extends State<FeedSettingsSheet> {
  late final MarketFeed _feed = context.read<MarketFeed>();
  late int _lastCount = _feed.totalTicks;
  double _measured = 0;
  late final Timer _sampler;

  @override
  void initState() {
    super.initState();
    _sampler = Timer.periodic(const Duration(seconds: 1), (_) {
      final count = _feed.totalTicks;
      setState(() {
        _measured = (count - _lastCount).toDouble();
        _lastCount = count;
      });
    });
  }

  @override
  void dispose() {
    _sampler.cancel();
    super.dispose();
  }

  int _presetIndex(double rate) {
    var best = 0;
    for (var i = 0; i < FeedSettingsSheet.presets.length; i++) {
      if ((FeedSettingsSheet.presets[i] - rate).abs() <
          (FeedSettingsSheet.presets[best] - rate).abs()) {
        best = i;
      }
    }
    return best;
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<MarketFeed>();
    final theme = Theme.of(context);
    final rate = feed.ticksPerSecondPerStock;
    final index = _presetIndex(rate);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Market feed (simulated)', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Streaming'),
              subtitle: Text(
                feed.isRunning ? 'Ticks are flowing' : 'Prices are frozen',
              ),
              value: feed.isRunning,
              onChanged: (on) => on ? feed.start() : feed.stop(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Tick rate per stock')),
                Text(
                  '${_fmt(rate)}/s',
                  style: numeric(
                    theme.textTheme.titleSmall,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Slider(
              value: index.toDouble(),
              max: (FeedSettingsSheet.presets.length - 1).toDouble(),
              divisions: FeedSettingsSheet.presets.length - 1,
              label: '${_fmt(FeedSettingsSheet.presets[index])}/s',
              onChanged: (v) => feed.ticksPerSecondPerStock =
                  FeedSettingsSheet.presets[v.round()],
            ),
            Text(
              'Target ${_fmt(rate * 10)} ticks/s across 10 stocks · '
              'measured ${_measured.toStringAsFixed(0)}/s',
              style: numeric(
                theme.textTheme.bodySmall,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (rate >= 5) ...[
              const SizedBox(height: 8),
              Text(
                'Stress level. Ticks are coalesced per frame, so the UI '
                'rebuilds each row at most once per frame.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
