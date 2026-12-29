import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/price_table.dart';
import '../lib/price_export.dart';
import '../lib/pending_order_xlsx.dart';

const sample=[
  PriceRow(id:'a',name:'Cá thu',unit:'kg',retail:200000,wholesale:180000,physical:5000,available:4000,tierThreshold:1000,tierPrice:190000),
  PriceRow(id:'b',name:'Mực ống loại đặc biệt kích thước lớn',unit:'kg',retail:250000,wholesale:230000,physical:3000,available:2500),
];

void main(){
  for(final width in [320.0,390.0,1024.0]){
    testWidgets('Compact price table width $width',(tester)async{
      tester.view.physicalSize=Size(width,800);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? edited;
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:CompactPriceTable(rows:sample,onEdit:(id)=>edited=id))));
      expect(find.byType(Table),findsOneWidget);
      expect(find.text('200.000'),findsOneWidget);
      expect(find.text('180.000'),findsOneWidget);
      expect(find.text('Kho: 5'),findsOneWidget);
      await tester.tap(find.text('Cá thu'));
      expect(edited,'a');
      expect(tester.takeException(),isNull);
    });
  }
  test('Export selected price only and retain numeric Excel cell',(){
    final retail=customerPriceRows(sample,false),wholesale=customerPriceRows(sample,true);
    expect(retail.first.price,200000);
    expect(retail.first.note,contains('190.000'));
    expect(wholesale.first.price,180000);
    expect(wholesale.first.note,isEmpty);
    final xml=utf8.decode(customerPricesXlsx(wholesale,wholesale:true),allowMalformed:true);
    expect(xml,contains('<v>180000</v>'));
    expect(xml,isNot(contains('<v>200000</v>')));
    expect(xml,isNot(contains('190.000')));
    expect(xml,contains('Bảng giá sỉ'));
  });
  testWidgets('Price PNG renders with Flutter engine', (tester) async {
    final bytes = await tester.runAsync(() => customerPricesPng(
      customerPriceRows(sample,false),wholesale:false,date:DateTime(2026,12,29),page:1,pages:1));
    expect(bytes,isNotNull);
    expect(bytes!.take(8).toList(),[137,80,78,71,13,10,26,10]);
    expect(bytes.length,greaterThan(100));
  });
}
