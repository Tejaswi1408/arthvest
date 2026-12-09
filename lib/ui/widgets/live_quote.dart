import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../market/quote.dart';
import '../../market/quote_store.dart';
import '../theme.dart';

/// Rebuilds [builder] whenever [symbol] ticks, and only then.
///
/// The binding is by symbol, never by list position, so reordering or
/// removing rows cannot attach a price to the wrong stock. When this widget
/// leaves the tree its listener is removed, so a removed row stops receiving
/// updates.
class LiveQuote extends StatelessWidget {
  const LiveQuote({super.key, required this.symbol, required this.builder});

  final String symbol;
  final Widget Function(BuildContext context, Quote quote) builder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Quote>(
      valueListenable: context.read<QuoteStore>().watch(symbol),
      builder: (context, quote, _) => builder(context, quote),
    );
  }
}

/// Briefly tints its background green or red when a new tick arrives.
class TickFlash extends StatefulWidget {
  const TickFlash({
    super.key,
    required this.quote,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(4)),
  });

  final Quote quote;
  final Widget child;
  final BorderRadius borderRadius;

  /// Long enough to register at a glance at normal tick rates; at stress
  /// rates each new tick simply restarts it.
  static const Duration duration = Duration(milliseconds: 700);

  @override
  State<TickFlash> createState() => _TickFlashState();
}

class _TickFlashState extends State<TickFlash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: TickFlash.duration,
    value: 1, // start fully faded: nothing to flash until a tick arrives
  );
  Color _color = Colors.transparent;

  @override
  void didUpdateWidget(TickFlash old) {
    super.didUpdateWidget(old);
    final quote = widget.quote;
    final isNewTick =
        quote.symbol == old.quote.symbol &&
        quote.sequence != old.quote.sequence;
    if (isNewTick && quote.move != PriceMove.flat) {
      _color = quote.move == PriceMove.up ? AppColors.gain : AppColors.loss;
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) => DecoratedBox(
        decoration: BoxDecoration(
          color: _color.withValues(alpha: 0.32 * (1 - _fade.value)),
          borderRadius: widget.borderRadius,
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}
