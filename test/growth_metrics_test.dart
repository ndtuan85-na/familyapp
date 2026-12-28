import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/growth_metrics.dart';
void main(){
  test('period totals count only posted sales, returns, period expenses and adjustments',(){
    final d=DateTime(2026,12,25);
    final r=summarizeGrowth([
      {'status':'posted','kind':'sale','createdAt':d,'summary':{'grossVnd':135000,'cogsVnd':95000},'surchargeVnd':5000,'discountVnd':10000,'lines':[{'productName':'Cá','total':135000,'cogsVnd':95000}]},
      {'status':'posted','kind':'saleReturn','createdAt':d,'refundVnd':20000,'cogsReversedVnd':10000},
      {'status':'posted','kind':'expense','createdAt':DateTime(2026,8,1),'periodKey':'2026-12','amountVnd':3000},
      {'status':'posted','kind':'purchaseReturn','createdAt':d,'profitAdjustmentVnd':1000},
      {'status':'pending','kind':'sale','createdAt':d,'summary':{'grossVnd':999999}},
    ],d,3,(v)=>v as DateTime?);
    expect(r.months.map((m)=>m.key),['2026-10','2026-11','2026-12']);
    expect(r.revenue,110000);expect(r.cost,85000);expect(r.expenses,3000);expect(r.profit,23000);expect(r.orders,1);expect(r.products['Cá'],135000);
  });
}
