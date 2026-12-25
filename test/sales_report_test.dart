import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/sales_report.dart';

SaleRow row(String status, {Map<String,dynamic> extra = const {}, Map<String,dynamic> customer = const {}}) =>
    SaleRow('id-001', {
      'status':status, 'counterpartyName':'Khách hàng', 'counterpartyPhone':'0900000000',
      'grossVnd':120000,'discountVnd':20000,'paidVnd':30000,
      'scheduledAt':DateTime(2026,12,24,10), 'createdAt':DateTime(2026,12,23,23,59),
      'confirmedAt':status=='confirmed'?DateTime(2026,12,25,12):null,
      'lines':[{'productName':'Cá','quantityMilli':1250,'unit':'kg'}],
      ...extra
    },customer,(x)=>x is DateTime?x:null);

void main() {
  final now=DateTime(2026,12,24,11);
  test('Pending includes past dates; overdue is strictly pending', () {
    expect(row('pending').matches(SaleFilter.pending,now),isTrue);
    expect(row('pending').matches(SaleFilter.overdue,now),isTrue);
    expect(row('confirmed').matches(SaleFilter.overdue,now),isFalse);
    expect(row('cancelled').matches(SaleFilter.overdue,now),isFalse);
    expect(row('pending').overdue(DateTime(2026,12,24,9)),isFalse);
    expect(row('confirmed').matches(SaleFilter.delivered,now),isTrue);
    expect(row('cancelled').matches(SaleFilter.cancelled,now),isTrue);
  });
  test('Filter date is inclusive and uses selected basis', () {
    final d=DateTime(2026,12,24);
    expect(row('pending').inRange(SaleDateBasis.scheduled,d,d),isTrue);
    expect(row('pending').inRange(SaleDateBasis.created,d,d),isFalse);
    expect(row('pending').inRange(SaleDateBasis.confirmed,d,d),isFalse);
    expect(row('pending').inRange(SaleDateBasis.confirmed,null,null),isTrue);
    expect(row('confirmed').inRange(SaleDateBasis.confirmed,DateTime(2026,12,25),DateTime(2026,12,25)),isTrue);
  });
  test('Order totals and contacts correctly report historical values', () {
    final r=row('pending',customer:{'phone':'0988888888'});
    expect(r.phone,'0988888888'); expect(row('pending').phone,'0900000000');
    expect(r.total,100000); expect(r.unpaidAtOrder,70000); expect(r.items,'Cá: 1.25 kg');
  });
  test('CSV includes surcharge and reconciles totals', () {
    final r=row('pending',extra:{'surchargeVnd':50000});
    expect(r.total,150000);
    expect(r.unpaidAtOrder,120000);
    final csv=salesCsv([r],now,(d)=>d?.toIso8601String()??'',cached:false,actorLabel:(_)=>'Bạn');
    expect(csv,contains('"Giảm giá (đ)","Phụ thu (đ)","Thành tiền (đ)"'));
    expect(csv,contains(',120000,20000,50000,150000,30000,120000,'));
  });
  test('CSV preserves UTF-8, quoted text, leading zero phones and safe cells', () {
    final r=row('pending',extra:{'counterpartyName':'=1+1','deliveryNote':'a,"b"\nc'});
    final csv=salesCsv([r],now,(d)=>d?.toIso8601String()??'',cached:false,actorLabel:(_)=>'Bạn',localActionLabel:(_)=>'Xác nhận chờ đồng bộ');
    expect(csv.startsWith('\uFEFF'),isTrue);
    expect(csv,contains('"\'=1+1"'));
    expect(csv,contains('"\'0900000000"'));
    expect(csv,contains('"a,""b""\r\nc"'));
    expect(csv,contains(',120000,20000,0,100000,30000,70000,'));
    expect(csv,contains('Xác nhận chờ đồng bộ'));
    expect(csv,contains('Chưa giao · Quá hẹn'));
    expect(csv, isNot(contains('Đã giao"')));
  });
}
