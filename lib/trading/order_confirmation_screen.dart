import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../portfolio/models.dart';
import '../portfolio/portfolio_controller.dart';
import '../ui/navigation.dart';
import '../ui/theme.dart';

class OrderConfirmationScreen extends StatelessWidget {
  const OrderConfirmationScreen({super.key, required this.result});

  final OrderFilled result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = result.order;
    final color = order.side == OrderSide.buy ? AppColors.gain : AppColors.loss;
    final holding = context.select<PortfolioController, Holding?>(
      (c) => c.portfolio.holdings[order.symbol],
    );

    void goHome(HomeTab? tab) {
      if (tab != null) context.read<HomeTabController>().value = tab;
      Navigator.of(context).popUntil((route) => route.isFirst);
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Order placed'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Icon(Icons.check_circle_rounded, size: 64, color: color),
            const SizedBox(height: 12),
            Text(
              '${order.side.label} order executed',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${order.quantity} × ${order.symbol} @ ${order.price.format()}',
              textAlign: TextAlign.center,
              style: numeric(theme.textTheme.bodyLarge),
            ),
            const SizedBox(height: 24),
            Card.filled(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _row(context, 'Order ID', order.id),
                    _row(context, 'Executed at', _time(order.executedAt)),
                    _row(context, 'Executed price', order.price.format()),
                    _row(context, 'Quantity', groupIndian(order.quantity)),
                    _row(
                      context,
                      order.side == OrderSide.buy
                          ? 'Amount debited'
                          : 'Amount credited',
                      order.value.format(),
                    ),
                    _row(
                      context,
                      'Wallet balance',
                      result.balanceAfter.format(),
                    ),
                    _row(
                      context,
                      'Position now',
                      holding == null
                          ? 'Closed'
                          : '${groupIndian(holding.quantity)} @ avg ${holding.averageCost.format()}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => goHome(HomeTab.holdings),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('View holdings'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => goHome(null),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: numeric(
                theme.textTheme.bodyMedium,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _time(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}
