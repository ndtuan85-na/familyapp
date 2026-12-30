import 'customer_groups.dart';
// Read-only report projection. Never modifies stock, balance, or status.
enum SaleFilter { pending, delivered, overdue, cancelled, all }
enum SaleDateBasis { scheduled, created, confirmed }

String saleFilterLabel(SaleFilter f) => switch(f) {
  SaleFilter.pending => 'Chưa giao',
  SaleFilter.delivered => 'Đã giao',
  SaleFilter.overdue => 'Quá hẹn',
  SaleFilter.cancelled => 'Đã hủy',
  SaleFilter.all => 'Tất cả',
};
int _number(dynamic x) => x is num && x.isFinite ? x.toInt() : 0;
String _text(dynamic x) => (x ?? '').toString().trim();

class SaleRow {
  const SaleRow(this.id, this.data, this.customer, this.dateOf);
  final String id;
  final Map<String,dynamic> data;
  final Map<String,dynamic> customer;
  final DateTime? Function(dynamic) dateOf;
  String get group => saleCustomerGroup(customer,data);
  String get status => _text(data['status']);
  bool get pending => status == 'pending';
  bool get delivered => status == 'confirmed';
  bool get cancelled => status == 'cancelled';
  String get name => _text(data['counterpartyName']).isNotEmpty
      ? _text(data['counterpartyName'])
      : _text(customer['name']).isNotEmpty ? _text(customer['name']) : 'Chưa có tên';
  String get phone => _text(customer['phone']).isNotEmpty ? _text(customer['phone']) : _text(data['counterpartyPhone']);
  String get address => _text(customer['address']).isNotEmpty ? _text(customer['address']) : _text(data['counterpartyAddress']);
  String get note => _text(data['deliveryNote']);
  String get creator => _text(data['createdBy']);
  String get confirmer => _text(data['confirmedBy']);
  DateTime? get scheduled => dateOf(data['scheduledAt']);
  DateTime? get created => dateOf(data['createdAt']);
  DateTime? get confirmed => dateOf(data['confirmedAt']);
  int get gross => _number(data['grossVnd']);
  int get discount => _number(data['discountVnd']);
  int get surcharge => _number(data['surchargeVnd']);
  int get total => gross + surcharge - discount;
  int get paid => _number(data['paidVnd']);
  int get unpaidAtOrder => total - paid;
  bool overdue(DateTime now) => pending && scheduled != null && scheduled!.isBefore(now);
  String statusLabel(DateTime now) => pending ? (overdue(now) ? 'Chưa giao · Quá hẹn' : 'Chưa giao')
      : delivered ? 'Đã giao' : cancelled ? 'Đã hủy' : 'Chưa rõ';
  bool matches(SaleFilter filter, DateTime now) => switch(filter) {
    SaleFilter.pending => pending,
    SaleFilter.delivered => delivered,
    SaleFilter.overdue => overdue(now),
    SaleFilter.cancelled => cancelled,
    SaleFilter.all => true,
  };
  DateTime? date(SaleDateBasis basis) => switch(basis) {
    SaleDateBasis.scheduled => scheduled,
    SaleDateBasis.created => created,
    SaleDateBasis.confirmed => confirmed,
  };
  bool inRange(SaleDateBasis basis, DateTime? from, DateTime? through) {
    if (from == null && through == null) return true;
    final d = date(basis);
    if (d == null) return false;
    if (from != null && d.isBefore(DateTime(from.year,from.month,from.day))) return false;
    if (through != null && !d.isBefore(DateTime(through.year,through.month,through.day+1))) return false;
    return true;
  }
  List<Map> get lines => (data['lines'] is List ? data['lines'] as List : const []).whereType<Map>().toList();
  String get items => lines.map((line) {
    final q = _number(line['quantityMilli']) / 1000;
    final quantity = q.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    return '${line['productName'] ?? line['productId'] ?? 'Mặt hàng'}: $quantity ${line['unit'] ?? ''}${_text(line['note']).isEmpty?'':' (${_text(line['note'])})'}';
  }).join('; ');
}

// Preserve the supplied within-group order (priority, date or value).
Map<String,List<SaleRow>> groupedSaleRows(Iterable<SaleRow> rows) {
  final groups=<String,List<SaleRow>>{};
  for(final row in rows){(groups[row.group]??=[]).add(row);}
  final keys=groups.keys.toList()..sort(compareCustomerGroups);
  return {for(final key in keys)key:groups[key]!};
}
List<SaleRow> sortedSaleGroups(Iterable<SaleRow> rows)=>groupedSaleRows(rows).values.expand((x)=>x).toList();

// CSV is explicitly UTF-8 BOM for Excel. Prevent spreadsheet formula injection
// in arbitrary names, phones, addresses and notes. Phone stays textual.
String _csvText(String value, {bool phone = false}) {
  value = value.replaceAll('\r\n','\n').replaceAll('\r','\n');
  final probe = value.trimLeft();
  final safe = (phone && value.isNotEmpty) || RegExp(r'^[=+\-@]').hasMatch(probe)
      || RegExp(r'^[\t\n]').hasMatch(value) ? "'$value" : value;
  return '"${safe.replaceAll('"','""')}"';
}
String salesCsv(List<SaleRow> rows, DateTime now, String Function(DateTime?) formatDate,
    {required bool cached, required String Function(String) actorLabel, String Function(String)? localActionLabel}) {
  final output = StringBuffer('\uFEFF');
  output.writeln([
    'Mã đơn','Trạng thái','Tên người mua','Nhóm khách','Số điện thoại','Địa chỉ','Mặt hàng',
    'Ngày lập','Hẹn giao','Xác nhận giao','Tiền hàng (đ)','Giảm giá (đ)','Phụ thu (đ)',
    'Thành tiền (đ)','Đã thu khi lập (đ)','Còn phải thu khi lập (đ)','Người lập','Người xác nhận','Ghi chú giao','Thao tác chờ trên máy','Nguồn'
  ].map((v)=>_csvText(v)).join(','));
  for (final row in sortedSaleGroups(rows)) {
    final cells = [
      _csvText(row.id),_csvText(row.statusLabel(now)),_csvText(row.name),_csvText(row.group),_csvText(row.phone,phone:true),
      _csvText(row.address),_csvText(row.items),_csvText(formatDate(row.created)),_csvText(formatDate(row.scheduled)),
      _csvText(formatDate(row.confirmed)),'${row.gross}','${row.discount}','${row.surcharge}','${row.total}','${row.paid}','${row.unpaidAtOrder}',
      _csvText(actorLabel(row.creator)),_csvText(actorLabel(row.confirmer)),_csvText(row.note),
      _csvText(localActionLabel?.call(row.id) ?? ''),
      _csvText(cached ? 'Dữ liệu đệm' : 'Máy chủ'),
    ];
    output.writeln(cells.join(','));
  }
  return output.toString().replaceAll('\n','\r\n');
}
