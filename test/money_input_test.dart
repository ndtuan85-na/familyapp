import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/money_input.dart';
import '../lib/order_amount.dart';

void main() {
  test('Initial, filled and restored amounts preserve exact VND', () {
    final c = MoneyController(text: 530600);
    addTearDown(c.dispose);
    expect(c.text, '530.600');
    c.text = '1300000';
    expect(c.text, '1.300.000');
    expect(c.selection.baseOffset, c.text.length);
    c.setAmount(200000.0);
    expect(c.text, '200.000');
    expect(parseOrderAmount(c.text, 'Tiền'), 200000);
    c.setAmount('1,300,000');
    expect(c.text, '1.300.000');
    c.setAmount(0);
    expect(c.text, '0');
    c.clear();
    expect(c.text, '');
    expect(moneyText(null), '');
    expect(moneyText('0200000'), '200.000');
    expect(moneyText('-500'), '-500');
    expect(moneyText('1.25'), '1.25');
  });

  test('Typing, pasting and cursor edits', () {
    const f = MoneyInput();
    const empty = TextEditingValue.empty;
    expect(f.formatEditUpdate(empty, const TextEditingValue(text: '530600')).text,
        '530.600');
    expect(f.formatEditUpdate(empty, const TextEditingValue(text: '1,300,000')).text,
        '1.300.000');
    expect(f.formatEditUpdate(empty, const TextEditingValue(text: '1 300 000')).text,
        '1.300.000');
    expect(f.formatEditUpdate(empty, const TextEditingValue(text: '-500')), empty);
    expect(f.formatEditUpdate(empty, const TextEditingValue(text: 'abc')), empty);
    const old = TextEditingValue(text: '123.456', selection: TextSelection.collapsed(offset: 4));
    const deletedDot = TextEditingValue(text: '123456', selection: TextSelection.collapsed(offset: 3));
    final result = f.formatEditUpdate(old, deletedDot);
    expect(result.text, '12.456');
    expect(result.selection.extentOffset, 3);
    const edited = TextEditingValue(text: '1923.456', selection: TextSelection.collapsed(offset: 2));
    final mid = f.formatEditUpdate(old, edited);
    expect(mid.text, '1.923.456');
    expect(mid.selection.extentOffset, 3);
  });

  testWidgets('Real money field updates on typing and full-debt button', (tester) async {
    final c = MoneyController();
    final q = TextEditingController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      TextField(key: const Key('money'), controller: c, inputFormatters: const [MoneyInput()]),
      TextField(key: const Key('qty'), controller: q),
      TextButton(onPressed: () => c.setAmount(530600), child: const Text('Thanh toán hết nợ')),
    ]))));
    await tester.enterText(find.byKey(const Key('money')), '1300000');
    expect(c.text, '1.300.000');
    await tester.tap(find.text('Thanh toán hết nợ'));
    await tester.pump();
    expect(c.text, '530.600');
    expect(parseOrderAmount(c.text, 'Tiền'), 530600);
    await tester.enterText(find.byKey(const Key('qty')), '0,5');
    expect(q.text, '0,5');
    expect(parseOrderQuantity(q.text, 'Số lượng'), 500);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    q.dispose();
  });
}
