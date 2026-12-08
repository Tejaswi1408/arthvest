import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/stocks.dart';
import '../../ui/navigation.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/quote_tile.dart';
import '../market_feed.dart';
import '../quote_store.dart';
import 'feed_settings_sheet.dart';

/// Live overview of all instruments.
class MarketScreen extends StatelessWidget {
  const MarketScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Markets'),
        actions: [
          const _FeedStatusChip(),
          IconButton(
            tooltip: 'Feed settings',
            icon: const Icon(Icons.tune),
            onPressed: () => showFeedSettings(context),
          ),
        ],
      ),
      body: Column(
        children: [
          const _MarketBreadth(),
          const QuoteHeader(),
          const Divider(),
          Expanded(
            child: ListView.separated(
              itemCount: StockCatalog.all.length,
              separatorBuilder: (_, _) => const Divider(indent: 16),
              itemBuilder: (context, index) {
                final symbol = StockCatalog.all[index].symbol;
                return QuoteTile(
                  key: ValueKey(symbol),
                  symbol: symbol,
                  onTap: () => openOrderTicket(context, symbol),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Advances / declines across the universe; updates once per tick batch.
class _MarketBreadth extends StatelessWidget {
  const _MarketBreadth();

  @override
  Widget build(BuildContext context) {
    final store = context.read<QuoteStore>();
    final text = Theme.of(context).textTheme;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: store.batches,
        builder: (context, _) {
          var up = 0;
          var down = 0;
          for (final symbol in store.symbols) {
            final sign = store.latest(symbol).change.paise.sign;
            if (sign > 0) up++;
            if (sign < 0) down++;
          }
          final flat = store.symbols.length - up - down;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Text('Advances ', style: text.bodySmall),
                Text(
                  '$up',
                  style: numeric(
                    text.bodySmall,
                    color: AppColors.gain,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Text('Declines ', style: text.bodySmall),
                Text(
                  '$down',
                  style: numeric(
                    text.bodySmall,
                    color: AppColors.loss,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Text('Unchanged ', style: text.bodySmall),
                Text(
                  '$flat',
                  style: numeric(text.bodySmall, weight: FontWeight.w700),
                ),
                const Spacer(),
                Expanded(
                  flex: 2,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: Row(
                      children: [
                        if (up > 0)
                          Expanded(
                            flex: up,
                            child: Container(height: 4, color: AppColors.gain),
                          ),
                        if (flat > 0)
                          Expanded(
                            flex: flat,
                            child: Container(
                              height: 4,
                              color: AppColors.neutral,
                            ),
                          ),
                        if (down > 0)
                          Expanded(
                            flex: down,
                            child: Container(height: 4, color: AppColors.loss),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FeedStatusChip extends StatelessWidget {
  const _FeedStatusChip();

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<MarketFeed>();
    final running = feed.isRunning;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Row(
        children: [
          Icon(
            Icons.circle,
            size: 8,
            color: running ? AppColors.gain : AppColors.neutral,
          ),
          const SizedBox(width: 6),
          Text(
            running ? 'LIVE' : 'PAUSED',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(letterSpacing: 1),
          ),
        ],
      ),
    );
  }
}
