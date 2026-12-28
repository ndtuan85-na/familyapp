import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/growth_charts.dart';
void main(){
  test('scale shows negative profit and zero baseline',(){
    final s=ChartScale([-25000,0,135000]);expect(s.min,lessThanOrEqualTo(-25000));expect(s.max,greaterThanOrEqualTo(135000));expect(s.fraction(0),inExclusiveRange(0,1));
    expect(ChartScale([0,0]).hasValues,isFalse);expect(ChartScale([1,2],money:false).step,1);
  });
  for(final width in [320.0,390.0,900.0]){
    testWidgets('chart renders and selects month at width $width',(t)async{
      t.view.physicalSize=Size(width,800);t.view.devicePixelRatio=1;
      addTearDown(t.view.resetPhysicalSize);addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MaterialApp(home:Scaffold(body:Padding(padding:const EdgeInsets.all(28),child:MonthlyBarChart(months:const ['2026-10','2026-11','2026-12'],series:const [ChartSeries('Doanh thu',revenueColor,[0,100000,135000]),ChartSeries('Giá vốn',costColor,[0,50000,95000]),ChartSeries('Lợi nhuận',profitColor,[0,50000,-20000])])))));
      await t.pumpAndSettle();expect(t.takeException(),isNull);expect(find.text('135.000 đ'),findsOneWidget);
      await t.tap(find.text('11/26'));await t.pump();expect(find.text('100.000 đ'),findsOneWidget);expect(t.takeException(),isNull);
    });
  }

  for(final width in [320.0,390.0,900.0]){
    testWidgets('trend and capital chart at width $width',(t)async{
      t.view.physicalSize=Size(width,800);t.view.devicePixelRatio=1;
      addTearDown(t.view.resetPhysicalSize);addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:Padding(padding:const EdgeInsets.all(28),child:Column(children:[
        TrendLineChart(labels:const ['Q1/26','Q2/26','Q3/26'],series:const [ChartSeries('Doanh thu',revenueColor,[1,100000,135000]),ChartSeries('Lợi nhuận',profitColor,[0,50000,-20000])]),
        const CapitalDonut(slices:[0,50000,150000])
      ]))))));
      await t.pumpAndSettle();expect(t.takeException(),isNull);expect(find.text('135.000 đ'),findsOneWidget);
      await t.tap(find.text('Q2/26'));await t.pump();expect(find.text('100.000 đ'),findsOneWidget);expect(t.takeException(),isNull);
    });
  }
}
