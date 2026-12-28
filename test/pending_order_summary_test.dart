import 'package:flutter_test/flutter_test.dart';
import '../lib/pending_order_summary.dart';
import '../lib/sales_report.dart';
SaleRow row(String id,String status,String customer,int q,String unit) => SaleRow(id, {'status':status,'counterpartyId':customer,'lines':[{'productId':'fish','productName':'Ca','unit':unit,'quantityMilli':q}]}, {}, (_) => null);
void main(){
 test('pending only, grouped by customer and unit',(){
 final rows=[row('a','pending','x',500,'kg'),row('b','pending','x',1000,'kg'),row('c','confirmed','x',9000,'kg'),row('d','pending','y',1000,'lit')];
 expect(pendingCustomers(rows).length,2);
 expect(pendingCustomers(rows)['customer:x']!.length,2);
 expect(packingItems(rows)['id:fish|kg']!.milli,1500);
 expect(packingItems(rows)['id:fish|lit']!.milli,1000);
 expect(pendingQuantity(500),'0,5');
 expect(pendingQuantity(10000),'10');
 });
}
