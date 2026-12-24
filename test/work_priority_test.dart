import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/work_priority.dart';
import 'package:seafood_family_app/sales_report.dart';
import 'package:seafood_family_app/order_amount.dart';
void main(){
  final now=DateTime(2026,12,24,12);
  DateTime? dateOf(dynamic x)=>x is DateTime?x:null;
  SaleRow row(String id,String status,DateTime? at)=>SaleRow(id,{'status':status,'scheduledAt':at},{},dateOf);
  test('overdue first then earliest scheduled, delivered last',(){
    final rows=[row('done','confirmed',now),row('unknown','pending',null),row('soon','pending',now.add(const Duration(hours:1))),row('late','pending',now.subtract(const Duration(days:1)))];
    rows.sort((a,b)=>compareSaleRows(a,b,now,SaleSort.priority));
    expect(rows.map((x)=>x.id).toList(),['late','soon','unknown','done']);
  });
  test('age is oldest outstanding posted invoice, ignore closed or pending',(){
    final ages=debtAges([
      {'kind':'sale','status':'posted','dueVnd':10,'counterpartyId':'c','createdAt':DateTime(2026,12,1)},
      {'kind':'sale','status':'posted','dueVnd':0,'counterpartyId':'c','createdAt':DateTime(2026,1,1)},
      {'kind':'sale','status':'pending','dueVnd':100,'counterpartyId':'c','createdAt':DateTime(2026,1,1)},
      {'kind':'sale','status':'posted','dueVnd':10,'counterpartyId':'c'},
    ],true,dateOf);
    expect(ages['c']!.days(now),23);
    expect(ages['c']!.openCount,2);
    expect(ages['c']!.undated,1);
  });
  test('purchase discount allocation exact, never negative row cost',(){
    expect(purchaseDiscountParts([100,300,0],101),[25,76,0]);
    expect(purchaseDiscountParts([1,1,0],2),[1,1,0]);
    expect(()=>purchaseDiscountParts([100],101),throwsStateError);
  });
}
