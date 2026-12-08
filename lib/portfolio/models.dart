import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../core/percent.dart';
import '../core/stocks.dart';

enum OrderSide {
  buy,
  sell;

  String get label => this == buy ? 'Buy' : 'Sell';
}

/// An executed market order.
@immutable
class Order {
  const Order({
    required this.id,
    required this.symbol,
    required this.side,
    required this.quantity,
    required this.price,
    required this.executedAt,
  });

  final String id;
  final String symbol;
  final OrderSide side;
  final int quantity;

  /// LTP at the moment of submission.
  final Money price;
  final DateTime executedAt;

  /// quantity × price, exact.
  Money get value => price * quantity;

  Map<String, Object?> toJson() => {
    'id': id,
    'symbol': symbol,
    'side': side.name,
    'quantity': quantity,
    'pricePaise': price.paise,
    'executedAt': executedAt.toUtc().toIso8601String(),
  };

  static Order? tryFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final symbol = json['symbol'];
    final side = OrderSide.values.asNameMap()[json['side']];
    final quantity = json['quantity'];
    final price = json['pricePaise'];
    final at = json['executedAt'];
    final executedAt = at is String ? DateTime.tryParse(at) : null;
    if (id is! String ||
        symbol is! String ||
        side == null ||
        quantity is! int ||
        price is! int ||
        executedAt == null) {
      return null;
    }
    return Order(
      id: id,
      symbol: symbol,
      side: side,
      quantity: quantity,
      price: Money(price),
      executedAt: executedAt.toLocal(),
    );
  }
}

/// A position in one stock.
///
/// Stores the exact total cost ([costBasis]) rather than an average price;
/// the average is derived for display, so repeated buys never accumulate
/// rounding error.
@immutable
class Holding {
  const Holding({
    required this.symbol,
    required this.quantity,
    required this.costBasis,
  });

  final String symbol;
  final int quantity;

  /// Total amount paid for the shares still held.
  final Money costBasis;

  Money get averageCost => costBasis.divideRounded(quantity);

  Money currentValue(Money ltp) => ltp * quantity;
  Money pnl(Money ltp) => currentValue(ltp) - costBasis;
  Percent pnlPercent(Money ltp) => Percent.ratio(pnl(ltp), costBasis);

  Map<String, Object?> toJson() => {
    'symbol': symbol,
    'quantity': quantity,
    'costBasisPaise': costBasis.paise,
  };

  static Holding? tryFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final symbol = json['symbol'];
    final quantity = json['quantity'];
    final cost = json['costBasisPaise'];
    if (symbol is! String ||
        !StockCatalog.contains(symbol) ||
        quantity is! int ||
        quantity <= 0 ||
        cost is! int ||
        cost < 0) {
      return null;
    }
    return Holding(symbol: symbol, quantity: quantity, costBasis: Money(cost));
  }
}

/// Wallet balance, open positions and order history.
@immutable
class Portfolio {
  Portfolio({
    required this.cash,
    Map<String, Holding> holdings = const {},
    List<Order> orders = const [],
  }) : holdings = Map.unmodifiable(holdings),
       orders = List.unmodifiable(orders);

  static const Money startingCash = Money.rupees(1000000); // ₹10,00,000
  static const int maxStoredOrders = 1000;

  factory Portfolio.initial() => Portfolio(cash: startingCash);

  final Money cash;
  final Map<String, Holding> holdings;

  /// Newest first.
  final List<Order> orders;

  int quantityHeld(String symbol) => holdings[symbol]?.quantity ?? 0;

  /// The portfolio after [order] fills. The order must already have passed
  /// validation; violating that is a programming error.
  Portfolio apply(Order order) {
    final existing = holdings[order.symbol];
    final next = Map<String, Holding>.of(holdings);
    final Money cashAfter;

    switch (order.side) {
      case OrderSide.buy:
        if (order.value > cash) {
          throw StateError('Insufficient cash for $order');
        }
        cashAfter = cash - order.value;
        next[order.symbol] = Holding(
          symbol: order.symbol,
          quantity: (existing?.quantity ?? 0) + order.quantity,
          costBasis: (existing?.costBasis ?? Money.zero) + order.value,
        );
      case OrderSide.sell:
        final held = existing?.quantity ?? 0;
        if (existing == null || order.quantity > held) {
          throw StateError('Selling more than held for $order');
        }
        cashAfter = cash + order.value;
        final remaining = held - order.quantity;
        if (remaining == 0) {
          next.remove(order.symbol);
        } else {
          // Sold shares leave at average cost; the remaining shares keep
          // their proportional share of the cost basis.
          next[order.symbol] = Holding(
            symbol: order.symbol,
            quantity: remaining,
            costBasis: existing.costBasis.scale(remaining, held),
          );
        }
    }

    return Portfolio(
      cash: cashAfter,
      holdings: next,
      orders: [order, ...orders.take(maxStoredOrders - 1)],
    );
  }

  Map<String, Object?> toJson() => {
    'cashPaise': cash.paise,
    'holdings': [for (final h in holdings.values) h.toJson()],
    'orders': [for (final o in orders) o.toJson()],
  };

  static Portfolio? tryFromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final cash = json['cashPaise'];
    final rawHoldings = json['holdings'];
    final rawOrders = json['orders'];
    if (cash is! int ||
        rawHoldings is! List<Object?> ||
        rawOrders is! List<Object?>) {
      return null;
    }
    final holdings = [for (final raw in rawHoldings) ?Holding.tryFromJson(raw)];
    return Portfolio(
      cash: Money(cash),
      holdings: {for (final h in holdings) h.symbol: h},
      orders: [for (final raw in rawOrders) ?Order.tryFromJson(raw)],
    );
  }
}
