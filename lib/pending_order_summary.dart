import 'sales_report.dart';
import 'customer_groups.dart';

// Keep quantities in integer thousandths, including large whole quantities.
String pendingQuantity(int milli) {
  final n = milli.abs();
  final fraction = (n % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  return '${milli < 0 ? '-' : ''}${n ~/ 1000}${fraction.isEmpty ? '' : ',$fraction'}';
}

class PackingItem {
  PackingItem(this.name, this.unit, [this.note='']);
  final String name, unit,note;
  int milli = 0;
  final Set<String> orders = {};
  String get description => [pendingQuantity(milli), unit, name]
      .where((s) => s.isNotEmpty).join(' ') + (note.isEmpty?'':' ($note)');
}

Map<String, List<SaleRow>> pendingCustomers(Iterable<SaleRow> rows) {
  final result = <String, List<SaleRow>>{};
  for (final row in sortedSaleGroups(rows.where((r) => r.pending))) {
    final id = (row.data['counterpartyId'] ?? '').toString().trim();
    // Never merge different customers by a shared display name.
    (result[id.isEmpty ? 'order:${row.id}' : 'customer:$id'] ??= []).add(row);
  }
  return result;
}

Map<String, PackingItem> packingItems(Iterable<SaleRow> rows) {
  final result = <String, PackingItem>{};
  for (final row in rows.where((r) => r.pending)) {
    for (final line in row.lines) {
      final q = line['quantityMilli'];
      if (q is! num || !q.isFinite || q <= 0 || q.toInt() != q) continue;
      final id = (line['productId'] ?? '').toString().trim();
      final rawName = (line['productName'] ?? '').toString().trim();
      final name = rawName.isNotEmpty ? rawName : id.isNotEmpty ? id : 'Mặt hàng';
      final unit = (line['unit'] ?? '').toString().trim();
      final note=(line['note']??'').toString().trim();
      final key = '${id.isEmpty ? 'name:$name' : 'id:$id'}|$unit${note.isEmpty?'':'|$note'}';
      final item = result.putIfAbsent(key, () => PackingItem(name, unit,note));
      item.milli += q.toInt();
      item.orders.add(row.id);
    }
  }
  return result;
}

class PendingCustomerSummary {
  PendingCustomerSummary(this.rows)
      : name = rows.first.name,
        items = packingItems(rows).values.map((i) => i.description).join('; ');
  final List<SaleRow> rows;
  final String name, items;
  String get group=>rows.first.group;
  String get description => '$name: ${items.isEmpty ? 'Chưa có thông tin hàng' : items}';
  bool get hasIncompleteLines => rows.any((r) => r.lines.isEmpty || r.lines.any((l) {
    final q = l['quantityMilli'];
    return q is! num || !q.isFinite || q <= 0 || q.toInt() != q;
  }));
  String warning({required bool cached, required String Function(String) localLabel}) {
    final flags = <String>{
      if (cached) 'Dữ liệu có thể chưa mới nhất',
      if (hasIncompleteLines) 'Có dòng hàng thiếu hoặc sai số lượng, cần kiểm tra',
      for (final row in rows)
        if (localLabel(row.id).isNotEmpty) localLabel(row.id),
    };
    return flags.join('; ');
  }
}
List<PendingCustomerSummary> pendingSummaries(Iterable<SaleRow> rows) =>
    groupedSaleRows(rows.where((r)=>r.pending)).values.expand((r)=>pendingCustomers(r).values.map(PendingCustomerSummary.new)).toList();

Map<String,List<PendingCustomerSummary>> groupedPendingSummaries(Iterable<PendingCustomerSummary> summaries) {
  final result=<String,List<PendingCustomerSummary>>{};
  for(final row in summaries){(result[row.group]??=[]).add(row);}
  final keys=result.keys.toList()..sort(compareCustomerGroups);
  return {for(final key in keys) key:result[key]!};
}
String groupedPendingText(Iterable<PendingCustomerSummary> summaries,{required bool cached,required String Function(String) localLabel}) =>
  groupedPendingSummaries(summaries).entries.map((entry)=>[
    '${entry.key.toUpperCase()} — ${entry.value.length} khách',
    for(final g in entry.value) (){final warning=g.warning(cached:cached,localLabel:localLabel);return warning.isEmpty?g.description:'${g.description} [$warning]';}()
  ].join('\n')).join('\n\n');
