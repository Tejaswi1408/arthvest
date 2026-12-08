import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../ui/navigation.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/empty_state.dart';
import '../models.dart';
import '../portfolio_controller.dart';

/// Executed order history (newest first) and wallet balance.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  Future<void> _confirmReset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset account?'),
        content: Text(
          'Wallet goes back to ${Portfolio.startingCash.format()} and all '
          'holdings and orders are cleared. Watchlists are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await context.read<PortfolioController>().reset();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't reset the account. Try again."),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final portfolio = context.watch<PortfolioController>().portfolio;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (_) => _confirmReset(context),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'reset', child: Text('Reset account')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            title: const Text('Wallet balance'),
            trailing: Text(
              portfolio.cash.format(),
              style: numeric(
                theme.textTheme.titleMedium,
                weight: FontWeight.w700,
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: portfolio.orders.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No orders yet',
                    message: 'Orders you place are recorded here.',
                    actionLabel: 'Browse markets',
                    onAction: () => context.read<HomeTabController>().value =
                        HomeTab.markets,
                  )
                : ListView.separated(
                    itemCount: portfolio.orders.length,
                    separatorBuilder: (_, _) => const Divider(indent: 16),
                    itemBuilder: (context, i) =>
                        _OrderRow(order: portfolio.orders[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = order.side == OrderSide.buy ? AppColors.gain : AppColors.loss;
    final t = order.executedAt;
    String two(int v) => v.toString().padLeft(2, '0');
    final when =
        '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    return ListTile(
      dense: true,
      leading: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          order.side.label.toUpperCase(),
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(
        order.symbol,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${groupIndian(order.quantity)} @ ${order.price.format()} · $when',
        style: numeric(theme.textTheme.bodySmall),
      ),
      trailing: Text(
        order.value.format(),
        style: numeric(theme.textTheme.bodyMedium, weight: FontWeight.w600),
      ),
      onTap: () => openOrderTicket(context, order.symbol, side: order.side),
    );
  }
}
