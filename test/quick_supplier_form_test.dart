import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/customer_search.dart';
import '../lib/quick_supplier_form.dart';

void main() {
  for(final width in [320.0,390.0]){
    testWidgets('add from supplier search and select at width $width',(tester)async{
      tester.view.physicalSize=Size(width,800);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String,String>? selected;
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>TextButton(
        onPressed:()async{
          selected=await chooseSupplier(context,[{'id':'old','name':'Gì Trinh','phone':''}],
            onAdd:(ctx,query)=>showQuickSupplier(ctx,query:query,save:(n,p,a)async{
              expect(n,'Nhà cung cấp mới');
              return {'id':'s_new','name':n,'phone':p,'address':a};
            }));
        },child:const Text('Tìm NCC'))))));
      await tester.tap(find.text('Tìm NCC'));await tester.pumpAndSettle();
      expect(find.text('Thêm nhà cung cấp mới'),findsOneWidget);
      await tester.enterText(find.byType(TextField).first,'Nhà cung cấp mới');
      await tester.pumpAndSettle();
      expect(find.text('Kết quả: 0'),findsOneWidget);
      await tester.tap(find.text('Thêm nhà cung cấp mới'));await tester.pumpAndSettle();
      final fields=find.descendant(of:find.byType(QuickSupplierDialog),matching:find.byType(TextField));
      expect(tester.widget<TextField>(fields.first).controller?.text,'Nhà cung cấp mới');
      await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
      expect(selected?['id'],'s_new');
      expect(tester.takeException(),isNull);
    });
  }

  testWidgets('empty list phone prefill, validate and retry without losing form',(tester)async{
    var attempts=0;
    Map<String,String>? selected;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>TextButton(
      onPressed:()async{
        selected=await chooseSupplier(context,[],onAdd:(ctx,query)=>showQuickSupplier(ctx,query:query,
          save:(n,p,a)async{
            attempts++;
            expect(p,'0901234567');
            if(attempts==1)throw StateError('Thử lại');
            return {'id':'s1','name':n,'phone':p};
          }));
      },child:const Text('Mở'))))));
    await tester.tap(find.text('Mở'));await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first,'0901234567');await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm nhà cung cấp mới'));await tester.pumpAndSettle();
    final fields=find.descendant(of:find.byType(QuickSupplierDialog),matching:find.byType(TextField));
    expect(tester.widget<TextField>(fields.at(1)).controller?.text,'0901234567');
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(attempts,0);
    await tester.enterText(fields.first,'Cửa hàng A');
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(find.text('Thử lại'),findsOneWidget);
    expect(tester.widget<TextField>(fields.first).controller?.text,'Cửa hàng A');
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(attempts,2);expect(selected?['id'],'s1');
  });

  testWidgets('existing supplier selection does not open creation form',(tester)async{
    Map<String,String>? selected;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>TextButton(
      onPressed:()async{
        selected=await chooseSupplier(context,[{'id':'old','name':'Gì Trinh','phone':''}],
          onAdd:(ctx,query)async=>throw StateError('Unexpected create'));
      },child:const Text('Mở'))))));
    await tester.tap(find.text('Mở'));await tester.pumpAndSettle();
    await tester.tap(find.text('Gì Trinh'));await tester.pumpAndSettle();
    expect(selected?['id'],'old');
    expect(tester.takeException(),isNull);
  });
}
