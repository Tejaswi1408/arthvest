import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/money.dart';
import '../core/stocks.dart';
import '../market/quote.dart';
import '../market/quote_store.dart';
import '../portfolio/models.dart';
import '../portfolio/order_validation.dart';
import '../portfolio/portfolio_controller.dart';
import '../ui/theme.dart';
import '../ui/widgets/live_quote.dart';
import 'order_confirmation_screen.dart';

/// Simulated market order form for a single stock.
///
/// The LTP, order value and funds check are all live: they are recomputed on
/// every tick from the quote store. The price actually charged is read again
/// by [PortfolioController.placeMarketOrder] at the instant of submission.
class OrderTicketScreen extends StatefulWidget {
  const OrderTicketScreen({
    super.key,
    required this.symbol,
    this.initialSide = OrderSide.buy,
  });

  final String symbol;
  final OrderSide initialSide;

  @override
  State<OrderTicketScreen> createState() => _OrderTicketScreenState();
}

class _OrderTicketScreenState extends State<OrderTicketScreen> {
  late String _symbol = widget.symbol;
  late OrderSide _side = widget.initialSide;
  final _quantity = TextEditingController();

  /// Don't shout "Enter a quantity" before the user has typed anything.
  bool _quantityTouched = false;

  /// Rejection from the last submit attempt (e.g. price moved past balance).
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _quantity.addListener(() {
      if (_submitError != null || !_quantityTouched) {
        setState(() {
          _quantityTouched = true;
          _submitError = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _submit(int quantity) async {
    FocusScope.of(context).unfocus();
    final result = await context.read<PortfolioController>().placeMarketOrder(
      symbol: _symbol,
      side: _side,
      quantity: quantity,
    );
    if (!mounted) return;
    switch (result) {
      case OrderFilled():
        // Physical confirmation on devices; a no-op where unsupported.
        // Fire-and-forget: navigation must never wait on the vibration.
        unawaited(HapticFeedback.mediumImpact());
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => OrderConfirmationScreen(result: result),
          ),
        );
      case OrderRejected(:final message):
        setState(() => _submitError = message);
    }
  }

  void _changeSide(OrderSide side) {
    setState(() {
      _side = side;
      _submitError = null;
    });
  }

  void _changeSymbol(String symbol) {
    setState(() {
      _symbol = symbol;
      _submitError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sideColor = _side == OrderSide.buy ? AppColors.gain : AppColors.loss;
    return Scaffold(
      appBar: AppBar(title: Text('${_side.label} $_symbol')),
      body: SafeArea(
        // Everything inside depends on the live price and wallet; the static
        // header is passed in so it is not rebuilt on every tick.
        child: _LiveOrderBody(
          key: ValueKey(_symbol),
          symbol: _symbol,
          side: _side,
          quantity: _quantity,
          quantityTouched: _quantityTouched,
          submitError: _submitError,
          onSubmit: _submit,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _InstrumentHeader(symbol: _symbol, onChanged: _changeSymbol),
              const SizedBox(height: 16),
              SegmentedButton<OrderSide>(
                segments: const [
                  ButtonSegment(value: OrderSide.buy, label: Text('BUY')),
                  ButtonSegment(value: OrderSide.sell, label: Text('SELL')),
                ],
                selected: {_side},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _changeSide(s.single),
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: sideColor.withValues(alpha: 0.22),
                  selectedForegroundColor: sideColor,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstrumentHeader extends StatelessWidget {
  const _InstrumentHeader({required this.symbol, required this.onChanged});

  final String symbol;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButton<String>(
                value: symbol,
                isDense: true,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                items: [
                  for (final s in StockCatalog.symbols)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (s) => s == null ? null : onChanged(s),
              ),
              const SizedBox(height: 2),
              Text(
                StockCatalog.bySymbol(symbol).name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        LiveQuote(
          symbol: symbol,
          builder: (context, quote) {
            final color = AppColors.forSign(quote.change.paise.sign);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TickFlash(
                  quote: quote,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      quote.ltp.format(),
                      style: numeric(
                        theme.textTheme.headlineSmall,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Text(
                  '${quote.change.format(signed: true, symbol: false)} '
                  '(${quote.changePercent.format()})',
                  style: numeric(theme.textTheme.bodySmall, color: color),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _LiveOrderBody extends StatelessWidget {
  const _LiveOrderBody({
    super.key,
    required this.symbol,
    required this.side,
    required this.quantity,
    required this.quantityTouched,
    required this.submitError,
    required this.onSubmit,
    required this.header,
  });

  final String symbol;
  final OrderSide side;
  final TextEditingController quantity;
  final bool quantityTouched;
  final String? submitError;
  final Future<void> Function(int quantity) onSubmit;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final portfolioController = context.watch<PortfolioController>();
    final portfolio = portfolioController.portfolio;
    final theme = Theme.of(context);

    return ValueListenableBuilder<Quote>(
      valueListenable: context.read<QuoteStore>().watch(symbol),
      builder: (context, quote, _) {
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: quantity,
          builder: (context, text, _) {
            final parsed = OrderValidation.parseQuantity(text.text);
            final qty = parsed.quantity;
            final fundsError = qty == null
                ? null
                : OrderValidation.check(
                    portfolio: portfolio,
                    symbol: symbol,
                    side: side,
                    quantity: qty,
                    price: quote.ltp,
                  );
            final quantityError = quantityTouched ? parsed.error : null;
            final orderValue = quote.ltp * (qty ?? 0);
            final held = portfolio.quantityHeld(symbol);
            final maxQty = side == OrderSide.buy
                ? (quote.ltp.isZero
                      ? 0
                      : portfolio.cash.paise ~/ quote.ltp.paise)
                : held;
            final canSubmit =
                qty != null &&
                fundsError == null &&
                !portfolioController.isSubmitting;

            final submitButton = FilledButton(
              onPressed: canSubmit ? () => onSubmit(qty) : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: side == OrderSide.buy
                    ? AppColors.gain
                    : AppColors.loss,
                foregroundColor: Colors.white,
              ),
              child: portfolioController.isSubmitting
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      qty == null
                          ? side.label.toUpperCase()
                          : '${side.label.toUpperCase()} $qty $symbol · ${orderValue.format()}',
                      style: numeric(null, weight: FontWeight.w700),
                    ),
            );

            // The form scrolls; the action bar stays pinned at the bottom
            // (and rides above the keyboard), so submit is always reachable.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      header,
                      TextField(
                        controller: quantity,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(
                          signed: true,
                          decimal: true,
                        ),
                        inputFormatters: [LengthLimitingTextInputFormatter(12)],
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => canSubmit ? onSubmit(qty) : null,
                        style: numeric(theme.textTheme.titleMedium),
                        decoration: InputDecoration(
                          labelText: 'Quantity (shares)',
                          border: const OutlineInputBorder(),
                          errorText: quantityError,
                          helperText: side == OrderSide.buy
                              ? 'Max affordable at LTP: ${groupIndian(maxQty)}'
                              : 'You hold ${groupIndian(held)}',
                          suffixIcon: maxQty > 0
                              ? TextButton(
                                  onPressed: () => quantity.text =
                                      '${maxQty.clamp(1, OrderValidation.maxQuantity)}',
                                  child: const Text('MAX'),
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SummaryCard(
                        rows: [
                          ('Market price (LTP)', quote.ltp.format()),
                          (
                            'Order value',
                            qty == null ? '—' : orderValue.format(),
                          ),
                          ('Available balance', portfolio.cash.format()),
                          if (side == OrderSide.buy)
                            (
                              'Balance after order',
                              qty == null || fundsError != null
                                  ? '—'
                                  : (portfolio.cash - orderValue).format(),
                            )
                          else
                            ('Shares held', groupIndian(held)),
                        ],
                      ),
                      if ((fundsError ?? submitError) case final error?) ...[
                        const SizedBox(height: 12),
                        _InlineError(message: error),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Market order · fills at the LTP at the moment you submit.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer,
                    border: Border(
                      top: BorderSide(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: submitButton,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            for (final (label, value) in rows)
              Padding(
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
                    Text(
                      value,
                      style: numeric(
                        theme.textTheme.bodyMedium,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}
