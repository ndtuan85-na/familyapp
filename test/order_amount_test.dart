import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/order_amount.dart';
void main() {
  test('Optional amounts and grouped VND', () {
    for (final input in ['', ' ', '0']) { expect(parseOrderAmount(input, 'fee'), 0); }
    for (final input in ['400000', '400.000', '400,000', '400 000']) { expect(parseOrderAmount(input, 'paid'), 400000); }
  });
  test('Reject invalid or negative amounts', () {
    for (final input in ['-1', 'abc', '12.34', '1,2.3']) { expect(() => parseOrderAmount(input, 'fee'), throwsStateError); }
  });
}
