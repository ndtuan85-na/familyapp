import 'dart:io';
import '../lib/preorder_logic.dart';
import '../lib/pending_order_xlsx.dart';

void main(List<String> args) {
  final d = SupplierDemand('p', 'Cá & mực', 'kg');
  d.requested = 2000;
  d.available = 500;
  d.notes['Làm sạch'] = 2000;
  File(
    args.single,
  ).writeAsBytesSync(supplierDemandXlsx([d], shortageOnly: true));
}
