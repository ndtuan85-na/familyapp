import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/preorder_logic.dart';

Map<String, dynamic> line(int q, {String note = ''}) => {
  'productId': 'fish',
  'productName': 'Cá thu',
  'unit': 'kg',
  'quantityMilli': q,
  'note': note,
};
void main() {
  final products = {
    'fish': <String, dynamic>{
      'name': 'Cá thu',
      'baseUnit': 'kg',
      'retailVnd': 200000,
      'wholesaleVnd': 180000,
      'retailThresholdMilli': 1000,
      'retailThresholdVnd': 190000,
    },
  };
  final stock = {
    'fish': <String, dynamic>{
      'qtyMilli': 5000,
      'holds': {'old': 4000},
    },
  };
  test('legacy group is unassigned and custom groups appear', () {
    expect(customerGroup({}), 'Chưa phân nhóm');
    expect(
      customerGroups([
        {'group': 'Tòa C'},
      ]),
      contains('Tòa C'),
    );
  });
  test('duplicates count together; clear customer shortage', () {
    final issues = preorderShortages('Anh A', [line(800), line(700)], stock);
    expect(issues.single.available, 1000);
    expect(issues.single.shortage, 500);
    expect(issues.single.toString(), contains('Anh A — Cá thu'));
    expect(issues.single.toString(), contains('còn bán được 1 kg'));
  });
  test('prices use aggregate quantity and preserve each note', () {
    final priced = pricedPreorderLines(
      [line(600, note: 'Làm sạch'), line(400, note: 'Cắt khúc')],
      products,
      false,
    );
    expect(priced.map((x) => x['unitPrice']), [190000, 190000]);
    expect(priced.first['note'], 'Làm sạch');
    expect(
      pricedPreorderLines([line(500)], products, false).single['unitPrice'],
      200000,
    );
    expect(
      pricedPreorderLines([line(500)], products, true).single['unitPrice'],
      180000,
    );
  });
  test('supplier total excludes closed orders and retains prep notes', () {
    final item = supplierDemand([
      {
        'status': 'open',
        'lines': [line(1500, note: 'Cắt khúc'), line(1000, note: 'Làm sạch')],
      },
      {
        'status': 'converted',
        'lines': [line(1000)],
      },
    ], stock).single;
    expect(item.requested, 2500);
    expect(item.shortage, 1500);
    expect(item.notes, {'Cắt khúc': 1500, 'Làm sạch': 1000});
  });
}
