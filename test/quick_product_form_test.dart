import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/quick_product_form.dart';
import '../lib/product_catalog_identity.dart';

void main(){
  test('catalog exact key normalizes case and spaces without removing accents',(){
    expect(productNameKey('  CÁ   THU  '),'cá thu');
    expect(productNameKey('Cá mú'),isNot(productNameKey('Cá mù')));
  });
  for(final width in [320.0,390.0]){
    testWidgets('prefill and select newly created item at width $width',(tester)async{
      tester.view.physicalSize=Size(width,800);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      QuickProductResult? result;
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(ctx)=>
        TextButton(onPressed:()async{
          result=await showDialog<QuickProductResult>(context:ctx,builder:(_)=>QuickProductDialog(
            initialName:'Cá chim',save:(n,c,u)async{
              expect(n,'Cá chim');expect(c,'Hải sản');expect(u,'kg');
              return QuickProductResult('p_new',{'name':n,'baseUnit':u},created:true);
            }));
        },child:const Text('Mở'))))));
      await tester.tap(find.text('Mở'));await tester.pumpAndSettle();
      expect(find.text('Cá chim'),findsOneWidget);
      expect(find.text('kg'),findsOneWidget);
      await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
      expect(result?.id,'p_new');expect(result?.created,isTrue);
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('invalid and failed save retain draft, allow retry',(tester)async{
    var attempts=0;
    QuickProductResult? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(ctx)=>
      TextButton(onPressed:()async{
        result=await showDialog<QuickProductResult>(context:ctx,builder:(_)=>QuickProductDialog(
          initialName:'',save:(n,c,u)async{
            attempts++;
            if(attempts==1)throw StateError('Thử lại');
            return QuickProductResult('old',{'name':n},created:false);
          }));
      },child:const Text('Mở'))))));
    await tester.tap(find.text('Mở'));await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(attempts,0);
    await tester.enterText(find.byType(TextField).first,'Mực');
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(find.text('Thử lại'),findsOneWidget);
    expect(find.text('Mực'),findsOneWidget);
    await tester.tap(find.text('Lưu và chọn'));await tester.pumpAndSettle();
    expect(result?.id,'old');expect(attempts,2);
  });
}
