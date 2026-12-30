import '../lib/preorder_logic.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError(name);
  print('PASS $name');
}

void main() {
  final l = <String, dynamic>{
    'productId': 'p',
    'productName': 'Cá',
    'quantityMilli': 1500,
    'unit': 'kg',
    'note': 'Cắt khúc',
  };
  final s = {
    'p': <String, dynamic>{
      'qtyMilli': 5000,
      'holds': {'old': 4000},
    },
  };
  final issue = preorderShortages('Khách A', [l], s).single;
  check(
    issue.available == 1000 &&
        issue.shortage == 500 &&
        issue.toString().contains('Khách A — Cá'),
    'customer and inventory shortage',
  );
  final p = {
    'p': <String, dynamic>{
      'name': 'Cá',
      'baseUnit': 'kg',
      'retailVnd': 200000,
      'retailThresholdMilli': 1000,
      'retailThresholdVnd': 190000,
      'wholesaleVnd': 180000,
    },
  };
  final rows = pricedPreorderLines([l], p, false);
  check(
    rows.single['unitPrice'] == 190000 &&
        rows.single['note'] == 'Cắt khúc' &&
        rows.single['total'] == 285000,
    'tier price and note',
  );
  final item = supplierDemand([
    {
      'status': 'open',
      'lines': [l],
    },
    {
      'status': 'converted',
      'lines': [l],
    },
  ], s).single;
  check(
    item.shortage == 500 && item.notes['Cắt khúc'] == 1500,
    'supplier shortage',
  );
  check(
    customerGroup({}) == 'Chưa phân nhóm' &&
        customerGroups([
          {'group': 'Tòa C'},
        ]).contains('Tòa C'),
    'legacy / custom groups',
  );
}
