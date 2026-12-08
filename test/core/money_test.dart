import 'package:arthvest/core/money.dart';
import 'package:arthvest/core/percent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money', () {
    test('formats with Indian grouping and two decimals', () {
      expect(const Money(0).format(), '₹0.00');
      expect(const Money(5).format(), '₹0.05');
      expect(const Money(128540).format(), '₹1,285.40');
      expect(const Money(100000000).format(), '₹10,00,000.00');
      expect(const Money(123456789012).format(), '₹1,23,45,67,890.12');
      expect(const Money(-12345).format(), '-₹123.45');
      expect(const Money(12345).format(signed: true), '+₹123.45');
      expect(const Money(12345).format(symbol: false), '123.45');
    });

    test('parses decimal strings exactly', () {
      expect(Money.tryParse('1285.4'), const Money(128540));
      expect(Money.tryParse('0.05'), const Money(5));
      expect(Money.tryParse('-3'), const Money(-300));
      expect(Money.tryParse('1.234'), isNull);
      expect(Money.tryParse('abc'), isNull);
      expect(
        Money.tryParse(const Money(-1205).toPlainString()),
        const Money(-1205),
      );
    });

    test('has no floating point drift where doubles would', () {
      // 0.1 + 0.2 != 0.3 with doubles.
      expect(
        Money.tryParse('0.1')! + Money.tryParse('0.2')!,
        Money.tryParse('0.3'),
      );
      // 3 × 1285.45 summed a thousand times stays exact.
      var total = Money.zero;
      for (var i = 0; i < 1000; i++) {
        total += const Money(128545) * 3;
      }
      expect(total, const Money(385635000));
    });

    test('divideRounded rounds half away from zero', () {
      expect(const Money(1000).divideRounded(3), const Money(333));
      expect(const Money(1001).divideRounded(2), const Money(501));
      expect(const Money(-1001).divideRounded(2), const Money(-501));
    });

    test('scale keeps proportional cost basis', () {
      expect(const Money(100000).scale(2, 3), const Money(66667));
      expect(const Money(100000).scale(0, 3), Money.zero);
    });

    test('groupIndian', () {
      expect(groupIndian(0), '0');
      expect(groupIndian(999), '999');
      expect(groupIndian(1000), '1,000');
      expect(groupIndian(100000), '1,00,000');
      expect(groupIndian(1000000), '10,00,000');
    });
  });

  group('Percent', () {
    test('ratio rounds to basis points', () {
      expect(Percent.ratio(const Money(1), const Money(3)).format(), '+33.33%');
      expect(
        Percent.ratio(const Money(-2), const Money(3)).format(),
        '-66.67%',
      );
      expect(
        Percent.ratio(const Money(5), const Money(128540)).format(),
        '0.00%',
      );
      expect(Percent.ratio(const Money(100), Money.zero), Percent.zero);
    });
  });
}
