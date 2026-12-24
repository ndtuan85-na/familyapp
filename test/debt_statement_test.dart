import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/debt_statement.dart';
DebtEvent? e(String id,String kind,int day,{int gross=0,int paid=0,int fee=0,int discount=0,int refund=0,int cash=0,int? reduction,String status='posted'})=>DebtEvent.from(id,{
 'status':status,'kind':kind,'summary':{'grossVnd':gross},'paidVnd':paid,'feeVnd':fee,'discountVnd':discount,'refundVnd':refund,'cashRefundVnd':cash,if(reduction!=null)'dueReductionVnd':reduction,
 // later settlements may have altered due; original cash still must be used.
 'dueVnd':0
},!['purchase','paySupplier','purchaseReturn'].contains(kind),DateTime(2026,12,day,12));
void main(){
 test('weekly customer statement includes old debt, multiple orders, installments, return, excludes pending',(){
  final events=[e('old','sale',1,gross:400000,paid:100000),e('one','sale',21,gross:500000,discount:50000),e('two','sale',22,gross:300000,paid:50000),e('receipt','collect',23,paid:500000),e('refund','saleReturn',23,refund:100000,cash:20000,reduction:80000),e('later','sale',30,gross:90000),e('pending','sale',24,gross:999999,status:'pending')].whereType<DebtEvent>();
  final s=DebtStatement(events,from:DateTime(2026,12,21),through:DateTime(2026,12,27));
  expect(s.opening,300000);expect(s.increase,750000);expect(s.paid,550000);expect(s.returnReduction,80000);expect(s.cash,530000);expect(s.closing,420000);expect(s.ledgerTotal,510000);
 });
 test('supplier debt includes fee, installment and supplier return',(){
  final s=DebtStatement([e('purchase','purchase',1,gross:900000,fee:100000,paid:100000)!,e('payment','paySupplier',8,paid:400000)!,e('return','purchaseReturn',9,refund:150000,cash:50000,reduction:100000)!]);
  expect(s.closing,400000);expect(s.cash,450000);
 });
 test('supplier statement subtracts purchase discount',(){
  final s=DebtStatement([e('purchase','purchase',1,gross:900000,fee:100000,discount:100000,paid:100000)!]);
  expect(s.closing,800000);
 });
 test('CSV escapes text and reports discrepancy',(){
  final s=DebtStatement([e('sale','sale',1,gross:100000)!]);
  final csv=debtStatementCsv('=1+1','09123456',s,90000,'Tất cả',false,(d)=>'$d');
  expect(csv,contains("'=1+1"));expect(csv,contains("'09123456"));expect(csv,contains('-10000'));
 });
}
