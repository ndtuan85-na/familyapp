import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/business_analytics.dart';
DateTime? date(dynamic v)=>v as DateTime?;
void main(){
  test('calendar filters and previous matching elapsed days',(){
    final now=DateTime(2026,12,28);
    final m=ReportPlan.create(ReportGranularity.month,now,now);
    expect(m.range.start,DateTime(2026,12,1));expect(m.range.end,DateTime(2026,12,29));
    expect(m.previous.end,DateTime(2026,11,29));expect(m.buckets.length,6);
    final w=ReportPlan.create(ReportGranularity.week,now,now);expect(w.range.days,1);expect(w.previous.days,1);
    final q=ReportPlan.create(ReportGranularity.quarter,now,now);expect(q.range.start,DateTime(2026,10,1));
    final y=ReportPlan.create(ReportGranularity.year,now,now);expect(y.range.start,DateTime(2026,1,1));
    final c=ReportPlan.create(ReportGranularity.custom,now,now,custom:ReportRange(DateTime(2026,11,28),DateTime(2026,12,4)));
    expect(c.previous.days,6);expect(c.buckets.map((b)=>b.days).reduce((a,b)=>a+b),6);
  });
  test('month expense proration exactly reconciles, leap year and window boundary',(){
    final e={'periodKey':'2024-02','amountVnd':100001};
    final a=expenseInRange(e,ReportRange(DateTime(2024,2,1),DateTime(2024,2,15)),date);
    final b=expenseInRange(e,ReportRange(DateTime(2024,2,15),DateTime(2024,3,1)),date);
    expect(a+b,100001);
    expect(expenseInRange(e,ReportRange(DateTime(2024,3,1),DateTime(2024,3,2)),date),0);
  });
  test('net report and rankings: discount, refund, restock cost, unique customer and units',(){
    final at=DateTime(2026,12,5);
    final rows=[
      {'kind':'sale','status':'posted','createdAt':at,'counterpartyId':'c1','discountVnd':1000,'surchargeVnd':500,'lines':[
        {'productId':'p1','productName':'Cá','total':10000,'cogsVnd':6000,'baseMilli':2000},
        {'productId':'p2','productName':'Mắm','total':5000,'cogsVnd':2000,'baseMilli':1000},
      ]},
      {'kind':'sale','status':'posted','createdAt':at,'counterpartyId':'c1','lines':[{'productId':'p1','productName':'Cá','total':5000,'cogsVnd':3000,'baseMilli':1000}]},
      {'kind':'saleReturn','status':'posted','createdAt':at,'refundVnd':2000,'cogsReversedVnd':1000,'lines':[{'productId':'p1','productName':'Cá','refundVnd':2000,'cogsReversedVnd':1000,'baseMilli':500}]},
      {'kind':'expense','status':'posted','periodKey':'2026-12-05','amountVnd':1000},
      {'kind':'purchaseReturn','status':'posted','createdAt':at,'profitAdjustmentVnd':300},
      {'kind':'sale','status':'pending','createdAt':at,'counterpartyId':'c2'}
    ];
    final r=businessReport(rows,ReportRange(DateTime(2026,12,1),DateTime(2027,1,1)),date,catalog:{'p1':{'baseUnit':'kg'},'p2':{'baseUnit':'lít'}});
    expect(r.total.revenue,17500);expect(r.total.cost,10000);expect(r.total.profit,6800);
    expect(r.total.orders,2);expect(r.total.customerIds,{'c1'});
    expect(r.ranked(ProductRank.quantity,unit:'kg').single.quantityMilli,2500);
    expect(r.ranked(ProductRank.revenue).first.revenue,12334);
    expect(r.ranked(ProductRank.margin).first.id,'p2');
    expect(r.ranked(ProductRank.profit).first.id,'p1');
  });
  test('cash follows actor, not receiving fund; excludes transfers and manual',(){
    final at=DateTime(2026,12,10);
    final r=cashReport([
      {'at':at,'source':'documents/a','delta':200,'actor':'a','owner':'b','kind':'salePayment'},
      {'at':at,'source':'documents/b','delta':-70,'actor':'b','owner':'b','kind':'purchasePayment'},
      {'at':at,'kind':'transfer','amount':500,'actor':'a'},
      {'at':at,'kind':'in','amount':1000,'actor':'b'},
      {'at':at,'source':'documents/c','delta':10,'actor':'unknown'},
    ],ReportRange(DateTime(2026,12,1),DateTime(2027,1,1)),date,(v)=>v=='a'?'Tuấn':v=='b'?'Uyên':null);
    expect(r.total.net,140);expect(r.byPerson['Tuấn']!.incoming,200);expect(r.byPerson['Uyên']!.outgoing,70);expect(r.byPerson['Chưa rõ người thực hiện']!.net,10);
  });
  test('capital uses stock cost and signed cash, not payable as positive capital',(){
    final r=CapitalSnapshot.fromRows([{'balance':-20},{'balance':10}],[{'valueVnd':50,'qtyMilli':5000,'reservedMilli':1000}],{'customer_a':{'balanceVnd':30},'supplier_b':{'balanceVnd':25}});
    expect(r.cash,-10);expect(r.net,45);expect(r.positiveSlices,[0,50,30]);
    expect(percentChange(100,0),isNull);expect(percentChange(80,100),-20);
  });
}
