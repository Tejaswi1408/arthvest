import 'package:flutter/material.dart';

import '../../core/stocks.dart';
import '../../market/quote.dart';
import '../theme.dart';
import 'live_quote.dart';

/// Column widths shared by [QuoteTile] and [QuoteHeader] so headers line up.
abstract final class QuoteColumns {
  static const double ltp = 96;
  static const double change = 88;
  static const double height = 60;
}

/// Dense header for a list of [QuoteTile]s.
class QuoteHeader extends StatelessWidget {
  const QuoteHeader({super.key, this.leading, this.trailing});

  /// Width of the rows' leading widget (e.g. a drag handle), if any.
  final double? leading;

  /// Width of the rows' trailing widget (e.g. a menu button), if any.
  final double? trailing;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      letterSpacing: 0.6,
    );
    return Padding(
      // Mirrors QuoteTile: 16 px gutters unless a leading/trailing widget
      // takes that place.
      padding: EdgeInsets.fromLTRB(leading ?? 16, 8, trailing ?? 16, 6),
      child: Row(
        children: [
          Expanded(child: Text('SYMBOL', style: style)),
          SizedBox(
            width: QuoteColumns.ltp,
            child: Text('LTP', style: style, textAlign: TextAlign.right),
          ),
          SizedBox(
            width: QuoteColumns.change,
            child: Text('CHG / %', style: style, textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

/// One live row: symbol, name, LTP (flashing on tick), change and change %.
///
/// Only the price/change part listens to the feed; the symbol/name part and
/// whatever [leading]/[trailing] a list adds are built once.
class QuoteTile extends StatelessWidget {
  const QuoteTile({
    super.key,
    required this.symbol,
    this.onTap,
    this.leading,
    this.trailing,
  });

  final String symbol;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stock = StockCatalog.bySymbol(symbol);
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: QuoteColumns.height,
        child: Row(
          children: [
            ?leading,
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: leading == null ? 16 : 0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      symbol,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stock.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Repaint boundary: a tick repaints just this cell, not the row.
            RepaintBoundary(
              child: LiveQuote(
                symbol: symbol,
                builder: (context, quote) => _PriceCells(quote: quote),
              ),
            ),
            if (trailing != null) trailing! else const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }
}

class _PriceCells extends StatelessWidget {
  const _PriceCells({required this.quote});

  final Quote quote;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = AppColors.forSign(quote.change.paise.sign);
    return Row(
      children: [
        SizedBox(
          width: QuoteColumns.ltp,
          child: Align(
            alignment: Alignment.centerRight,
            child: TickFlash(
              quote: quote,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Text(
                  quote.ltp.format(symbol: false),
                  style: numeric(text.titleSmall, weight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: QuoteColumns.change,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                quote.change.format(signed: true, symbol: false),
                style: numeric(text.bodySmall, color: color),
              ),
              const SizedBox(height: 2),
              Text(
                quote.changePercent.format(),
                style: numeric(
                  text.bodySmall,
                  color: color,
                  weight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
