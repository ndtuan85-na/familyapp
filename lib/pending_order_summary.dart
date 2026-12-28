import 'sales_report.dart';

String pendingQuantity(int milli) => (milli / 1000).toStringAsFixed(3)
    .replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

class PackingItem {
  PackingItem(this.name, this.unit);
  final String name, unit;
  int milli = 0;
  final Set<String> orders = {};
}

Map<String, List<SaleRow>> pendingCustomers(Iterable<SaleRow> rows) {
  final result = <String, List<SaleRow>>{};
  for (final row in rows.where((r) => r.pending)) {
    final id = (row.data['counterpartyId'] ?? '').toString().trim();
    (result[id.isEmpty ? 'order:${row.id}' : 'customer:$id'] ??= []).add(row);
  }
  return result;
}

Map<String, PackingItem> packingItems(Iterable<SaleRow> rows) {
  final result = <String, PackingItem>{};
  for (final row in rows.where((r) => r.pending)) {
    for (final line in row.lines) {
      final name = (line['productName'] ?? line['productId'] ?? 'Mặt hàng').toString();
      final unit = (line['unit'] ?? '').toString();
      final id = (line['productId'] ?? '').toString();
      final key = '${id.isEmpty ? 'name:$name' : 'id:$id'}|$unit';
      final item = result.putIfAbsent(key, () => PackingItem(name, unit));
      final q = line['quantityMilli'];
      if (q is num && q.isFinite && q > 0) { item.milli += q.toInt(); item.orders.add(row.id); }
    }
  }
  return result;
}
