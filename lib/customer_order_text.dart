import 'pending_order_summary.dart';
import 'sales_report.dart';

String _money(int amount) {
  final digits=amount.abs().toString();
  final out=StringBuffer();
  if(amount<0)out.write('-');
  for(var i=0;i<digits.length;i++){
    if(i>0&&(digits.length-i)%3==0)out.write('.');
    out.write(digits[i]);
  }
  return '${out.toString()} đ';
}

int _whole(dynamic value,String label){
  if(value is! num||!value.isFinite||value<0||value>9007199254740991||value.toInt()!=value){
    throw StateError('$label không hợp lệ. Kiểm tra lại đơn trước khi gửi khách.');
  }
  return value.toInt();
}
String _singleLine(dynamic value)=>(value??'').toString().trim().replaceAll(RegExp(r'\s+'),' ');

/// Customer-facing order details, using stored line totals and order amounts.
// The clipboard never contains other customers, internal user names or debt.
String customerOrderText(SaleRow row){
  if(!row.pending&&!row.delivered)throw StateError('Chỉ sao chép đơn chưa giao hoặc đã giao.');
  if(row.lines.isEmpty)throw StateError('Đơn chưa có mặt hàng.');
  final gross=_whole(row.data['grossVnd'],'Tiền hàng');
  final surcharge=_whole(row.data['surchargeVnd']??0,'Phụ thu');
  final discount=_whole(row.data['discountVnd']??0,'Giảm giá');
  var sum=0;
  final lines=<String>[];
  for(final line in row.lines){
    final quantity=_whole(line['quantityMilli'],'Số lượng');
    final total=_whole(line['total'],'Thành tiền dòng hàng');
    final name=_singleLine(line['productName']??line['productId']);
    final unit=_singleLine(line['unit']);
    if(quantity==0||name.isEmpty||unit.isEmpty)throw StateError('Có dòng hàng thiếu thông tin. Kiểm tra lại đơn.');
    final note=_singleLine(line['note']);
    sum+=total;
    lines.add('• $name · ${pendingQuantity(quantity)} $unit · ${_money(total)}${note.isEmpty?'':' ($note)'}');
  }
  if(sum!=gross||discount>gross||gross-discount+surcharge>9007199254740991)throw StateError('Tổng tiền không khớp các dòng hàng. Kiểm tra lại đơn trước khi gửi khách.');
  return [
    'Khách hàng: ${_singleLine(row.name)}',
    ...lines,
    if(surcharge>0||discount>0)'Tiền hàng: ${_money(gross)}',
    if(surcharge>0)'Phụ thu: +${_money(surcharge)}',
    if(discount>0)'Giảm giá: -${_money(discount)}',
    'Tổng tiền: ${_money(row.total)}',
  ].join('\n');
}
