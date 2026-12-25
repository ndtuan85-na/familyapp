import 'package:flutter_test/flutter_test.dart';
import '../lib/inventory_report.dart';
void main(){test('period and returned converted units',(){
 final r=InventoryReport({'a':{'kind':'purchase','status':'posted','createdAt':'2026-01-01','lines':[{'productId':'x','baseMilli':10000}]},'b':{'kind':'sale','status':'posted','createdAt':'2026-02-01','lines':[{'productId':'x','baseMilli':4000,'factorMilli':2000}]},'c':{'kind':'saleReturn','status':'posted','createdAt':'2026-02-02','originalId':'b','lines':[{'index':0,'productId':'x','quantityMilli':1000,'restock':true}]}},DateTime(2026,2),DateTime(2026,3),(v)=>DateTime.tryParse('$v'));
 expect(r.rows['x']!.opening,10000);expect(r.rows['x']!.closing,8000);expect(r.skipped,0);
 });}
