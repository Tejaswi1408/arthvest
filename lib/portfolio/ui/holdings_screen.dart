import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../../market/quote_store.dart';
import '../../ui/navigation.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/empty_state.dart';
import '../../ui/widgets/live_quote.dart';
import '../holdings_sorter.dart';
import '../models.dart';
import '../portfolio_controller.dart';

class HoldingsScreen extends StatefulWidget {
  const HoldingsScreen({super.key});

  @override
  State<HoldingsScreen> createState() => _HoldingsScreenState();
}

class _HoldingsScreenState extends State<HoldingsScreen> {
  // Lives only while the screen is visible, so nothing re-sorts off-screen.
  late final HoldingsSorter _sorter = HoldingsSorter(
    context.read<PortfolioController>(),
    context.read<QuoteStore>(),
  );

  @override
  void dispose() {
    _sorter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Holdings')),
      body: ListenableBuilder(
        listenable: _sorter,
        builder: (context, _) {
          final holdings = _sorter.order;
          if (holdings.isEmpty) {
            return EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No holdings yet',
              message: 'Stocks you buy will appear here with live P&L.',
              actionLabel: 'Browse markets',
              onAction: () =>
                  context.read<HomeTabController>().value = HomeTab.markets,
            );
          }
          return CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: _PortfolioSummary()),
              SliverToBoxAdapter(
                child: _SortBar(sorter: _sorter, count: holdings.length),
              ),
              const SliverToBoxAdapter(child: _HoldingsHeader()),
              const SliverToBoxAdapter(child: Divider()),
              SliverList.builder(
                itemCount: holdings.length,
                // Lazy lists match children by index unless told otherwise.
                // Resolving keys keeps each row's state (e.g. an in-flight
                // flash) with its stock when a re-sort moves it.
                findChildIndexCallback: (key) {
                  final symbol = (key as ValueKey<String>).value;
                  final index = holdings.indexWhere((h) => h.symbol == symbol);
                  return index < 0 ? null : index;
                },
                itemBuilder: (context, index) {
                  final holding = holdings[index];
                  return Column(
                    key: ValueKey(holding.symbol),
                    children: [
                      if (index > 0) const Divider(indent: 16),
                      _HoldingRow(holding: holding),
                    ],
                  );
                },
              ),
              const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
            ],
          );
        },
      ),
    );
  }
}

/// Totals computed from the same quote snapshot as the rows, recomputed once
/// per tick batch. Because a batch is applied synchronously before the next
/// frame, the totals always equal the sum of the visible rows.
class _PortfolioSummary extends StatelessWidget {
  const _PortfolioSummary();

  @override
  Widget build(BuildContext context) {
    final store = context.read<QuoteStore>();
    final controller = context.read<PortfolioController>();
    final theme = Theme.of(context);

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([store.batches, controller]),
        builder: (context, _) {
          final portfolio = controller.portfolio;
          var invested = Money.zero;
          var current = Money.zero;
          for (final h in portfolio.holdings.values) {
            invested += h.costBasis;
            current += h.currentValue(store.latest(h.symbol).ltp);
          }
          final pnl = current - invested;
          final pnlColor = AppColors.forSign(pnl.paise.sign);

          return Card.filled(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Current value', style: _label(theme)),
                  const SizedBox(height: 2),
                  Text(
                    current.format(),
                    style: numeric(
                      theme.textTheme.headlineSmall,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          label: 'Invested',
                          value: invested.format(),
                        ),
                      ),
                      Expanded(
                        child: _Stat(
                          label: 'Total P&L',
                          value: pnl.format(signed: true),
                          sub: Percent.ratio(pnl, invested).format(),
                          color: pnlColor,
                          alignEnd: true,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Available cash',
                          style: _label(theme),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        portfolio.cash.format(),
                        style: numeric(
                          theme.textTheme.bodyMedium,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

TextStyle? _label(ThemeData theme) => theme.textTheme.bodySmall?.copyWith(
  color: theme.colorScheme.onSurfaceVariant,
);

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.sub,
    this.color,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final String? sub;
  final Color? color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(label, style: _label(theme)),
        const SizedBox(height: 2),
        Text(
          value,
          style: numeric(
            theme.textTheme.titleSmall,
            color: color,
            weight: FontWeight.w700,
          ),
        ),
        if (sub != null)
          Text(
            sub!,
            style: numeric(
              theme.textTheme.bodySmall,
              color: color,
              weight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _SortBar extends StatelessWidget {
  const _SortBar({required this.sorter, required this.count});

  final HoldingsSorter sorter;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
      child: Row(
        children: [
          Text('$count held', style: _label(theme)),
          const SizedBox(width: 12),
          // Scrolls instead of overflowing on very narrow screens.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                children: [
                  for (final field in HoldingSortField.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: FilterChip(
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          field == sorter.field
                              ? '${field.label} ${sorter.descending ? '↓' : '↑'}'
                              : field.label,
                          // Arrows mean nothing to a screen reader; say it.
                          semanticsLabel: field == sorter.field
                              ? 'Sorted by ${field.label}, '
                                    '${_directionLabel(field, sorter.descending)}'
                              : 'Sort by ${field.label}',
                        ),
                        selected: field == sorter.field,
                        onSelected: (_) => sorter.sortBy(field),
                        tooltip: 'Sort by ${field.label}',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _directionLabel(HoldingSortField field, bool descending) =>
    field == HoldingSortField.symbol
    ? (descending ? 'Z to A' : 'A to Z')
    : (descending ? 'highest first' : 'lowest first');

/// Two-line column labels matching [_HoldingRow]'s layout (same flex
/// factors and padding), so each figure in a row has a name.
class _HoldingsHeader extends StatelessWidget {
  const _HoldingsHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      letterSpacing: 0.6,
      height: 1.4,
    );
    Widget cell(String text, int flex, TextAlign align) => Expanded(
      flex: flex,
      child: Text(text, style: style, textAlign: align),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          cell('SYMBOL\nQTY · AVG', 5, TextAlign.left),
          cell('LTP\nVALUE', 4, TextAlign.right),
          cell('P&L\nP&L %', 4, TextAlign.right),
        ],
      ),
    );
  }
}

/// One holding. Static facts (qty, avg) come from [holding]; LTP, value and
/// P&L come from the live quote and rebuild on its ticks only.
class _HoldingRow extends StatelessWidget {
  const _HoldingRow({required this.holding});

  final Holding holding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return InkWell(
      onTap: () => openOrderTicket(context, holding.symbol),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: RepaintBoundary(
          child: LiveQuote(
            symbol: holding.symbol,
            builder: (context, quote) {
              final pnl = holding.pnl(quote.ltp);
              final color = AppColors.forSign(pnl.paise.sign);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          holding.symbol,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${groupIndian(holding.quantity)} sh · avg ${holding.averageCost.format(symbol: false)}',
                          style: numeric(small),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        TickFlash(
                          quote: quote,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              quote.ltp.format(symbol: false),
                              style: numeric(
                                theme.textTheme.titleSmall,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          holding.currentValue(quote.ltp).format(symbol: false),
                          style: numeric(small),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          pnl.format(signed: true, symbol: false),
                          style: numeric(
                            theme.textTheme.titleSmall,
                            color: color,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          holding.pnlPercent(quote.ltp).format(),
                          style: numeric(
                            theme.textTheme.bodySmall,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
