import 'dart:io';
import '../lib/pending_order_summary.dart';
import '../lib/pending_order_xlsx.dart';
import '../lib/sales_report.dart';

void main(List<String> args) {
  SaleRow row(String id, String status, int amount) => SaleRow(id, {
    'status':status, 'counterpartyId':'a', 'counterpartyName':'Nguyễn Văn A & B',
    'lines':[{'productId':'fish','productName':'cá thu','quantityMilli':amount,'unit':'kg'}],
  }, {}, (_) => null);
  final groups=pendingSummaries([row('1','pending',500),row('2','pending',1000),row('3','confirmed',9000)]);
  File(args.single).writeAsBytesSync(pendingOrdersXlsx(groups,cached:false,localLabel:(_)=>''));
}
