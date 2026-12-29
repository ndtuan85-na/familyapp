import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/stock_alerts.dart';
import '../lib/stock_alert_screen.dart';

Map<String,dynamic> stock(int quantity, {int held=0,int version=1}) => {
  'qtyMilli':quantity,'holds':{if(held>0)'order-a':held},
  'reservedMilli':held,'version':version,
};
Map<String,dynamic> movement(String kind, String id, DateTime? when,
    {String status='posted',bool restock=true}) => {
  'kind':kind,'status':status,'createdAt':when,
  'lines':[{'productId':id,'baseMilli':1000,'restock':restock}],
};
final now=DateTime(2026,12,29,12);
DateTime? dateOf(dynamic x)=>x is DateTime?x:null;
List<StockAlertRow> report(Map<String,Map<String,dynamic>> stocks,
    List<Map<String,dynamic>> docs,{Map<String,Map<String,dynamic>>? products}) =>
    stockAlertRows(products:products??{for(final id in stocks.keys)id:{'name':id,'baseUnit':'kg'}},
        stocks:stocks,documents:docs,now:now,dateOf:dateOf);

void main() {
  test('available not physical stock, thresholds and all-reserved status',(){
    final low=StockQuantity.from(stock(5000,held:4500));
    expect(low.available,500);
    expect(low.level,StockLevel.low);
    expect(StockQuantity.from(stock(1000)).level,StockLevel.low);
    expect(StockQuantity.from(stock(1001)).level,StockLevel.normal);
    expect(StockQuantity.from(stock(5000,held:5000)).level,StockLevel.reserved);
    expect(StockQuantity.from(stock(0)).level,StockLevel.soldOut);
  });
  test('inconsistent holdings never show a false available quantity',(){
    expect(StockQuantity.from(stock(1000,held:2000)).available,isNull);
    expect(StockQuantity.from({'qtyMilli':5000,'holds':{},'reservedMilli':2000}).level,StockLevel.inconsistent);
    expect(StockQuantity.from({'qtyMilli':5000}).level,StockLevel.inconsistent);
    expect(StockQuantity.from(null).level,StockLevel.inconsistent);
    expect(StockQuantity.from({'qtyMilli':double.nan,'holds':{}}).level,StockLevel.inconsistent);
  });
  test('15 days from last real movement; pending and non-restocked returns ignored',(){
    final rows=report({'old':stock(5000),'recent':stock(5000),'returned':stock(5000)},[
      movement('purchase','old',DateTime(2026,12,14)),
      movement('sale','old',now,status:'pending'),
      movement('saleReturn','old',now,restock:false),
      movement('purchase','recent',DateTime(2026,12,1)),
      movement('sale','recent',DateTime(2026,12,15)),
      movement('purchase','returned',DateTime(2026,12,1)),
      movement('saleReturn','returned',now),
    ]);
    final byId={for(final r in rows)r.id:r};
    expect(byId['old']!.idleDays,15);
    expect(byId['old']!.slow,isTrue);
    expect(byId['recent']!.idleDays,14);
    expect(byId['recent']!.slow,isFalse);
    expect(byId['returned']!.idleDays,0);
    expect(rows.first.id,'old');
  });
  test('seeded catalog ignored, missing stock/historical dates marked unknown',(){
    final rows=report({'unused':stock(0,version:0),'unknown':stock(5000),'sold':stock(0)},[
      movement('sale','missing',now),
      movement('purchase','unknown',null),
      movement('sale','sold',now),
    ],products:{
      'catalog-only':{'name':'Danh mục chưa dùng'},
      'unused':{'name':'Chưa nhập'},
    });
    final byId={for(final r in rows)r.id:r};
    expect(byId.keys,unorderedEquals(['unknown','sold','missing']));
    expect(byId['unknown']!.unknownAge,isTrue);
    expect(byId['sold']!.quantity.level,StockLevel.soldOut);
    expect(byId['missing']!.quantity.level,StockLevel.inconsistent);
    expect(rows.first.id,'missing');
  });
  test('future/missing dates do not fabricate idle days and sold out is not stale',(){
    final rows=report({'a':stock(1000),'b':stock(0)},[
      movement('purchase','a',DateTime(2026,12,1)),
      movement('sale','a',DateTime(2027,1,1)),
      movement('purchase','b',DateTime(2026,12,1)),
    ]);
    final byId={for(final r in rows)r.id:r};
    expect(byId['a']!.unknownAge,isTrue);
    expect(byId['a']!.slow,isFalse);
    expect(byId['b']!.slow,isFalse);
  });
  for(final width in [320.0,390.0]){
    testWidgets('alert card wraps long names and both statuses at width $width',(tester)async{
      tester.view.physicalSize=Size(width,800);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final row=StockAlertRow('a','Cá thu một nắng loại đặc biệt rất dài','kg',StockQuantity.from(stock(5000,held:4500)),16);
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:ListView(children:[StockAlertCard(row:row)]))));
      await tester.pumpAndSettle();
      expect(find.text('Sắp hết'),findsOneWidget);
      expect(find.text('Tồn lâu'),findsOneWidget);
      expect(find.text('Không nhập/xuất: 16 ngày'),findsOneWidget);
      expect(tester.takeException(),isNull);
    });
  }
}
