import 'pending_order_summary.dart';
import 'order_amount.dart';

const defaultCustomerGroups = [
  'Khu A',
  'Khu B',
  'Khu xạ trị',
  'Ngoại viện',
  'Chưa phân nhóm',
];
String customerGroup(Map? data) {
  final name = '${data?['group'] ?? data?['counterpartyGroup'] ?? ''}'.trim();
  return name.isEmpty ? 'Chưa phân nhóm' : name;
}

List<String> customerGroups(Iterable<Map> rows) =>
    {...defaultCustomerGroups, ...rows.map(customerGroup)}.toList();
int preorderInt(dynamic value) => (value as num?)?.toInt() ?? 0;
List<Map<String, dynamic>> preorderLines(Map row) => [
  for (final l in row['lines'] as List? ?? [])
    Map<String, dynamic>.from(l as Map),
];
Map<String, int> preorderDemand(Iterable<Map> lines) {
  final out = <String, int>{};
  for (final l in lines) {
    final id = l['productId'] as String;
    out[id] = (out[id] ?? 0) + preorderInt(l['quantityMilli']);
  }
  return out;
}

int preorderPrice(Map p, int quantity, bool wholesale) {
  final retail = preorderInt(p['retailVnd']),
      bulk = preorderInt(p['wholesaleVnd']);
  if (wholesale)
    return p['wholesaleConfigured'] == true || bulk > 0 ? bulk : retail;
  final threshold = preorderInt(p['retailThresholdMilli']),
      tier = preorderInt(p['retailThresholdVnd']);
  return threshold > 0 && tier > 0 && quantity >= threshold ? tier : retail;
}

class PreorderShortage implements Exception {
  final String customer, product, unit;
  final int requested, stock, reserved;
  const PreorderShortage(
    this.customer,
    this.product,
    this.unit,
    this.requested,
    this.stock,
    this.reserved,
  );
  int get available => (stock - reserved).clamp(0, stock);
  int get shortage => (requested - available).clamp(0, requested);
  @override
  String toString() =>
      '$customer — $product: cần ${pendingQuantity(requested)} $unit; tồn thực ${pendingQuantity(stock)} $unit; đã giữ ${pendingQuantity(reserved)} $unit; còn bán được ${pendingQuantity(available)} $unit; thiếu ${pendingQuantity(shortage)} $unit.';
}

List<PreorderShortage> preorderShortages(
  String customer,
  Iterable<Map> lines,
  Map<String, Map<String, dynamic>> stocks,
) {
  final list = <PreorderShortage>[];
  for (final e in preorderDemand(lines).entries) {
    final l = lines.firstWhere((l) => l['productId'] == e.key),
        s = stocks[e.key] ?? {};
    final reserved = (s['holds'] as Map? ?? {}).values.fold<int>(
      0,
      (a, b) => a + preorderInt(b),
    );
    final issue = PreorderShortage(
      customer,
      '${l['productName'] ?? e.key}',
      '${l['unit'] ?? ''}',
      e.value,
      preorderInt(s['qtyMilli']),
      reserved,
    );
    if (issue.shortage > 0) list.add(issue);
  }
  return list;
}

List<Map<String, dynamic>> pricedPreorderLines(
  List<Map<String, dynamic>> lines,
  Map<String, Map<String, dynamic>> products,
  bool wholesale,
) {
  final totals = preorderDemand(lines);
  return [
    for (final l in lines)
      () {
        final id = l['productId'] as String,
            p =
                products[id] ??
                (throw StateError('Không còn mặt hàng ${l['productName']}'));
        if (p['baseUnit'] != l['unit'])
          throw StateError('Đơn vị mặt hàng đã thay đổi: ${l['productName']}');
        final q = preorderInt(l['quantityMilli']),
            price = preorderPrice(p, totals[id]!, wholesale);
        if (price <= 0) throw StateError('Chưa có giá bán: ${p['name']}');
        return <String, dynamic>{
          ...l,
          'productName': p['name'] ?? l['productName'],
          'factorMilli': 1000,
          'baseMilli': q,
          'unitPrice': price,
          'total': orderLineTotal(q, price),
          'priceTier': wholesale ? 'wholesale' : 'retail',
        };
      }(),
  ];
}

class SupplierDemand {
  SupplierDemand(this.id, this.name, this.unit);
  final String id, name, unit;
  int requested = 0, available = 0;
  final notes = <String, int>{};
  int get shortage => (requested - available).clamp(0, requested);
  String get noteText => notes.entries
      .map(
        (e) =>
            '${pendingQuantity(e.value)} $unit${e.key.isEmpty ? '' : ': ${e.key}'}',
      )
      .join('; ');
}

List<SupplierDemand> supplierDemand(
  Iterable<Map> orders,
  Map<String, Map<String, dynamic>> stocks,
) {
  final result = <String, SupplierDemand>{};
  for (final o in orders) {
    if (o['status'] != 'open') continue;
    for (final l in preorderLines(o)) {
      final id = l['productId'] as String;
      final item = result.putIfAbsent(
        id,
        () => SupplierDemand(id, '${l['productName']}', '${l['unit']}'),
      );
      final q = preorderInt(l['quantityMilli']),
          note = '${l['note'] ?? ''}'.trim();
      item.requested += q;
      item.notes[note] = (item.notes[note] ?? 0) + q;
    }
  }
  for (final e in result.entries) {
    final s = stocks[e.key] ?? {};
    final held = (s['holds'] as Map? ?? {}).values.fold<int>(
      0,
      (a, b) => a + preorderInt(b),
    );
    e.value.available = (preorderInt(s['qtyMilli']) - held).clamp(
      0,
      preorderInt(s['qtyMilli']),
    );
  }
  return result.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}
