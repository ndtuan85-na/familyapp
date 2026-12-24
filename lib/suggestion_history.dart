/// Read-only suggestions derived from completed household transactions.
/// Multiple lines of a product in one document count as one transaction.
class SuggestionHistory {
  final purchased = <String>{};
  final _partyCounts = <String, Map<String,int>>{};
  final _partyRecent = <String, Map<String,int>>{};
  final _productCounts = <String, Map<String,int>>{};
  final _productRecent = <String, Map<String,int>>{};
  final _partnerProducts = <String, Map<String, Map<String,int>>>{};

  Map<String,int> partyCounts(String kind) => _partyCounts[kind] ?? const {};
  Map<String,int> partyRecent(String kind) => _partyRecent[kind] ?? const {};
  Map<String,int> productCounts(String kind) => _productCounts[kind] ?? const {};
  Map<String,int> productRecent(String kind) => _productRecent[kind] ?? const {};
  Map<String,int> partnerProducts(String kind, String? party) =>
      _partnerProducts[kind]?[party] ?? const {};

  static void _record(Map<String,int> counts, Map<String,int> recent, String id, int time) {
    counts[id] = (counts[id] ?? 0) + 1;
    if (time > (recent[id] ?? 0)) recent[id] = time;
  }

  SuggestionHistory.fromRows(Iterable<Map<String,dynamic>> rows, int Function(dynamic) millis) {
    for (final row in rows) {
      final kind = row['kind'];
      if (row['status'] != 'posted' || (kind != 'purchase' && kind != 'sale')) continue;
      final k = kind as String;
      final party = '${row['counterpartyId'] ?? ''}';
      final time = millis(row['createdAt']);
      if (party.isNotEmpty) {
        _record(_partyCounts.putIfAbsent(k,()=>{}), _partyRecent.putIfAbsent(k,()=>{}), party, time);
      }
      final products = <String>{};
      for (final raw in (row['lines'] as List? ?? const [])) {
        if (raw is Map && raw['productId'] is String && (raw['productId'] as String).isNotEmpty) {
          products.add(raw['productId'] as String);
        }
      }
      if (k == 'purchase') purchased.addAll(products);
      for (final id in products) {
        _record(_productCounts.putIfAbsent(k,()=>{}), _productRecent.putIfAbsent(k,()=>{}), id, time);
        if (party.isNotEmpty) {
          final counts = _partnerProducts.putIfAbsent(k,()=>{}).putIfAbsent(party,()=>{});
          counts[id] = (counts[id] ?? 0) + 1;
        }
      }
    }
  }
}
