import 'package:flutter/material.dart';

import '../portfolio/models.dart';
import '../trading/order_ticket_screen.dart';

enum HomeTab { watchlist, markets, holdings, orders }

/// Which bottom tab is showing; lets deeper screens (e.g. the order
/// confirmation) send the user to Holdings.
class HomeTabController extends ValueNotifier<HomeTab> {
  HomeTabController() : super(HomeTab.watchlist);
}

/// Opens the Buy/Sell ticket pre-filled with [symbol].
Future<void> openOrderTicket(
  BuildContext context,
  String symbol, {
  OrderSide side = OrderSide.buy,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => OrderTicketScreen(symbol: symbol, initialSide: side),
    ),
  );
}
