import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/sale_stock.dart';
Map<String,dynamic> row(String id,int qty,[int factor=1000])=>{'productId':id,'quantityMilli':qty,'factorMilli':factor};
void verify(Map<String,int> demand,Map<String,int> available)=>requireSaleStock(demand,available,name:(id)=>id,unit:(_)=>'kg');
void main(){
  test('duplicate rows are summed: 6 + 5 exceeds 10',(){
    final demand=saleDemandByProduct([row('fish',6000),row('fish',5000)]);
    expect(demand,{'fish':11000});
    expect(()=>verify(demand,{'fish':10000}),throwsA(isA<SaleStockLimit>()));
  });
  test('same product across units, exactly 10 allowed',(){
    final demand=saleDemandByProduct([row('fish',1000,5000),row('fish',5000),row('shrimp',1000)]);
    expect(demand,{'fish':10000,'shrimp':1000});
    verify(demand,{'fish':10000,'shrimp':1000});
    expect(()=>verify(demand,{'fish':10000}),throwsA(isA<SaleStockLimit>()));
  });
  test('fractional quantities and remaining stock',(){
    final demand=saleDemandByProduct([row('fish',1250),row('fish',750)]);
    verify(demand,{'fish':2000});
    expect(()=>verify(demand,{'fish':1999}),throwsA(isA<SaleStockLimit>()));
    expect(stockQuantity(1250),'1.25');
  });
}
