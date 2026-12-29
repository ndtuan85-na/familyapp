// Read-only stock warnings. No writes, no changes to inventory or orders.
const lowStockMilli = 1000; // one base unit, inclusive
const slowStockDays = 15;

enum StockLevel { inconsistent, soldOut, reserved, low, normal }

int? _nonnegative(dynamic value) {
  if (value is! num || !value.isFinite || value < 0 ||
      value > 9007199254740991 || value.toInt() != value) return null;
  return value.toInt();
}

class StockQuantity {
  const StockQuantity(this.physical, this.held, this.level);
  final int? physical, held;
  final StockLevel level;
  int? get available => level == StockLevel.inconsistent || physical == null || held == null
      ? null : physical! - held!;

  factory StockQuantity.from(Map<String, dynamic>? row) {
    final physical = _nonnegative(row?['qtyMilli']);
    final holds = row?['holds'];
    int? held;
    if (holds is Map) {
      var sum = 0;
      var valid = true;
      for (final value in holds.values) {
        final q = _nonnegative(value);
        if (q == null || q == 0 || sum + q > 9007199254740991) {
          valid = false;
          break;
        }
        sum += q;
      }
      if (valid) held = sum;
    }
    final declared = row?['reservedMilli'];
    if (physical == null || held == null || held > physical ||
        (declared != null && _nonnegative(declared) != held)) {
      return StockQuantity(physical, held, StockLevel.inconsistent);
    }
    final available = physical - held;
    return StockQuantity(physical, held,
        physical == 0 ? StockLevel.soldOut
      : available == 0 ? StockLevel.reserved
      : available <= lowStockMilli ? StockLevel.low : StockLevel.normal);
  }
}

class StockAlertRow {
  const StockAlertRow(this.id, this.name, this.unit, this.quantity, this.idleDays);
  final String id, name, unit;
  final StockQuantity quantity;
  // Null means insufficient history, not zero days.
  final int? idleDays;
  bool get slow => (quantity.physical ?? 0) > 0 &&
      idleDays != null && idleDays! >= slowStockDays;
  bool get unknownAge => (quantity.physical ?? 0) > 0 && idleDays == null;
  bool get needsAttention => quantity.level != StockLevel.normal || slow || unknownAge;
  int get priority => switch (quantity.level) {
    StockLevel.inconsistent => 0,
    StockLevel.soldOut => 1,
    StockLevel.reserved => 2,
    StockLevel.low => 3,
    StockLevel.normal => slow ? 4 : unknownAge ? 5 : 6,
  };
}

String _text(dynamic value) => (value ?? '').toString().trim();
int _days(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// The age measures days since the most recent posted physical movement,
/// not expiry or age of an individual lot. Reservations and non-restocked
/// customer returns are not physical movements. Do not fabricate a date.
List<StockAlertRow> stockAlertRows({
  required Map<String, Map<String, dynamic>> products,
  required Map<String, Map<String, dynamic>> stocks,
  required Iterable<Map<String, dynamic>> documents,
  required DateTime now,
  required DateTime? Function(dynamic) dateOf,
}) {
  final last = <String, DateTime>{};
  final touched = <String>{};
  final uncertain = <String>{};
  for (final doc in documents) {
    final kind = doc['kind'];
    if (doc['status'] != 'posted' ||
        !['purchase','sale','saleReturn','purchaseReturn','internalUse'].contains(kind)) continue;
    final date = dateOf(doc['createdAt']);
    final validDate = date != null && !date.isAfter(now);
    final lines = doc['lines'];
    if (lines is! List) continue;
    for (final line in lines.whereType<Map>()) {
      if (kind == 'saleReturn' && line['restock'] != true) continue;
      final id = _text(line['productId']);
      if (id.isEmpty) continue;
      // Old documents may lack baseMilli, but a valid positive transaction
      // quantity is still evidence of physical movement for this purpose.
      final count = _nonnegative(line['baseMilli'] ?? line['quantityMilli']);
      touched.add(id);
      if (count == null || count == 0 || !validDate || date == null) {
        uncertain.add(id);
        continue;
      }
      final previous = last[id];
      if (previous == null || date.isAfter(previous)) last[id] = date;
    }
  }
  final result = <StockAlertRow>[];
  // Ignore catalog items never stocked (seeded products); include missing
  // stock records for products with posted movement as a reconciliation alert.
  for (final id in {...stocks.keys, ...touched}) {
    final stock = stocks[id], product = products[id];
    final q = StockQuantity.from(stock);
    if (q.physical == 0 && q.held == 0 && !touched.contains(id) &&
        (_nonnegative(stock?['version']) ?? 0) == 0) continue;
    final name = _text(product?['name']);
    final unit = _text(product?['baseUnit']);
    final stamp = last[id];
    final days = stamp == null || uncertain.contains(id) ? null : _days(stamp, now);
    result.add(StockAlertRow(id, name.isEmpty ? id : name,
        unit.isEmpty ? 'đv chuẩn' : unit, q, days));
  }
  result.sort((a,b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    if (a.slow && b.slow) {
      final age = b.idleDays!.compareTo(a.idleDays!);
      if (age != 0) return age;
    }
    final name = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return name != 0 ? name : a.id.compareTo(b.id);
  });
  return result;
}
