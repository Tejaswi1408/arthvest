import '../core/money.dart';
import 'models.dart';

/// Pure validation rules for the Buy/Sell ticket, shared by the form (for
/// inline errors) and the controller (as the final authority at submit).
abstract final class OrderValidation {
  static const int maxQuantity = 100000;

  /// Parses the quantity field. Returns either a quantity or an error.
  ///
  /// The raw text is validated rather than filtered with an input formatter,
  /// so a user who types `-5` or `2.5` sees *why* it is rejected.
  static ({int? quantity, String? error}) parseQuantity(String text) {
    final input = text.trim();
    if (input.isEmpty) return (quantity: null, error: 'Enter a quantity');
    if (RegExp(r'^-').hasMatch(input)) {
      return (quantity: null, error: 'Quantity cannot be negative');
    }
    if (input != '.' && RegExp(r'^\d*\.\d*$').hasMatch(input)) {
      return (
        quantity: null,
        error: 'Quantity must be a whole number of shares',
      );
    }
    if (!RegExp(r'^\d+$').hasMatch(input)) {
      return (quantity: null, error: 'Enter digits only');
    }
    // Long digit strings would overflow; anything this long is over the cap.
    final quantity = input.length > 9 ? null : int.parse(input);
    if (quantity == 0) {
      return (quantity: null, error: 'Quantity must be at least 1');
    }
    if (quantity == null || quantity > maxQuantity) {
      return (
        quantity: null,
        error: 'Maximum ${groupIndian(maxQuantity)} shares per order',
      );
    }
    return (quantity: quantity, error: null);
  }

  /// Funds / holdings check. Returns an error or null when the order can fill.
  static String? check({
    required Portfolio portfolio,
    required String symbol,
    required OrderSide side,
    required int quantity,
    required Money price,
  }) {
    switch (side) {
      case OrderSide.buy:
        final value = price * quantity;
        if (value > portfolio.cash) {
          return 'Insufficient balance: order needs ${value.format()}, '
              'available ${portfolio.cash.format()}';
        }
      case OrderSide.sell:
        final held = portfolio.quantityHeld(symbol);
        if (held == 0) return 'You do not hold any $symbol shares';
        if (quantity > held) {
          return 'You can sell at most $held $symbol shares';
        }
    }
    return null;
  }
}
