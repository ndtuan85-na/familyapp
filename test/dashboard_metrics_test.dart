import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/dashboard_metrics.dart';

void main() {
  test('today summary excludes pending and previous days, includes refunds and expense allocation', () {
    final today = DateTime(2026, 12, 24);
    final rows = <Map<String, dynamic>>[
      {'status':'posted','kind':'sale','createdAt':today,'summary':{'grossVnd':1000000},
       'discountVnd':100000,'lines':[{'cogsVnd':600000}]},
      {'status':'posted','kind':'saleReturn','createdAt':today,'refundVnd':150000,'cogsReversedVnd':100000},
      {'status':'posted','kind':'purchaseReturn','createdAt':today,'profitAdjustmentVnd':10000},
      {'status':'posted','kind':'expense','periodType':'day','periodKey':'2026-12-24','amountVnd':40000},
      {'status':'posted','kind':'expense','periodType':'month','periodKey':'2026-12','amountVnd':310000},
      {'status':'pending','kind':'sale','createdAt':today,'summary':{'grossVnd':99000000}},
      {'status':'posted','kind':'sale','createdAt':DateTime(2026,12,23),'summary':{'grossVnd':99000000}},
    ];
    final metrics = summarizeToday(rows, today, (value) => value is DateTime ? value : null);
    expect(metrics.revenue, 750000);
    expect(metrics.expenses, 50000);
    expect(metrics.profit, 210000);
  });
  test('empty data summary has zero values (UI handles cache uncertainty)', () {
    final data = summarizeToday([], DateTime(2026,1,1), (_) => null);
    expect([data.revenue,data.profit,data.expenses], [0,0,0]);
  });
}
