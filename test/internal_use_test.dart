import 'package:flutter_test/flutter_test.dart';
import '../lib/internal_use.dart';
import '../lib/inventory_report.dart';
import '../lib/business_analytics.dart';
import '../lib/stock_alerts.dart';

void main(){
  test('weighted average exact and reservation protected',(){
    expect(internalUseCost(475000,5000,500,4000),47500);
    expect(internalUseCost(100,3000,3000,3000),100);
    expect(internalUseCost(101,3000,1000,3000),34);
    expect(()=>internalUseCost(475000,5000,4500,4000),throwsStateError);
    expect(()=>internalUseCost(475000,5000,0,4000),throwsStateError);
  });
  test('family and gift costs separate, adjusted profit not cash flow',(){
    final rows=[
      {'kind':'sale','status':'posted','createdAt':'2026-12-02','summary':{'grossVnd':300000,'cogsVnd':200000}},
      {'kind':'internalUse','status':'posted','createdAt':'2026-12-03','reason':internalUseReasons[0],'inventoryValueRemovedVnd':30000},
      {'kind':'internalUse','status':'posted','createdAt':'2026-12-04','reason':internalUseReasons[1],'inventoryValueRemovedVnd':20000},
      {'kind':'internalUse','status':'posted','createdAt':'2027-01-01','reason':internalUseReasons[0],'inventoryValueRemovedVnd':90000},
    ];
    final r=businessReport(rows,ReportRange(DateTime(2026,12,1),DateTime(2027,1,1)),(x)=>DateTime.tryParse('$x')).total;
    expect(r.profit,100000);
    expect(r.internalUse.family,30000);
    expect(r.internalUse.gifts,20000);
    expect(r.personalUse,50000);
    expect(r.afterPersonalUse,50000);
    expect(r.expenses,0);
  });
  test('personal use reduces closing inventory without adding sales or costs',(){
    final rows=<String,Map<String,dynamic>>{
      'p':{'status':'posted','kind':'purchase','createdAt':'2026-12-01','lines':[{'productId':'x','baseMilli':5000}]},
      'u':{'status':'posted','kind':'internalUse','createdAt':'2026-12-02','inventoryValueRemovedVnd':47500,'reason':internalUseReasons[0],'lines':[{'productId':'x','baseMilli':500}]},
      'draft':{'status':'pending','kind':'internalUse','createdAt':'2026-12-03','inventoryValueRemovedVnd':95000,'lines':[{'productId':'x','baseMilli':1000}]}
    };
    DateTime? date(dynamic x)=>DateTime.tryParse('$x');
    final start=DateTime(2026,12,1),end=DateTime(2027,1,1);
    final inv=InventoryReport(rows,start,end,date);
    expect(inv.rows['x']!.internalUse,500);
    expect(inv.rows['x']!.closing,4500);
    expect(inv.rows['x']!.all,4500);
    final report=businessReport(rows.values,ReportRange(start,end),date);
    expect(report.total.personalUse,47500);
    expect(report.total.internalUse.family,47500);
    expect(report.total.internalUse.gifts,0);
    expect(report.total.afterPersonalUse,-47500);
    expect(report.total.revenue,0);
    expect(report.total.cost,0);
    expect(report.total.expenses,0);
    expect(report.total.profit,0);
    expect(report.total.orders,0);
    expect(report.products,isEmpty);
    final alerts=stockAlertRows(products:{'x':{'name':'Cá','baseUnit':'kg'}},
      stocks:{'x':{'qtyMilli':4500,'holds':<String,int>{},'reservedMilli':0}},
      documents:rows.values,now:DateTime(2026,12,5),dateOf:date);
    expect(alerts.single.idleDays,3);
  });
}
