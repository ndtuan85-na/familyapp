import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/order_amount.dart';

void main() {
  test('Exact quantity and conversion', () {
    expect(parseOrderQuantity('5', 'qty'), 5000);
    expect(parseOrderQuantity('1,250', 'qty'), 1250);
    expect(orderBaseMilli(1250, 2000), 2500);
    expect(() => orderBaseMilli(1, 1), throwsStateError);
    for (final input in ['', '0', 'NaN', 'Infinity', '-1', '1.0001', '1e3']) {
      expect(() => parseOrderQuantity(input, 'qty'), throwsStateError);
    }
  });
  test('Receipt totals with grouped VND and blank fee', () {
    final total = orderLineTotal(parseOrderQuantity('5', 'qty'), parseOrderAmount('80.000', 'price'));
    expect(total, 400000);
    expect(orderGross([total, parseOrderAmount('', 'fee')]), 400000);
    expect(orderGross([total, orderLineTotal(1500, 70000)]), 505000);
    expect(orderLineTotal(1, 500), 1);
    expect(() => orderGross([9007199254740991, 1]), throwsStateError);
  });
}
