import 'order_amount.dart';

/// All quantities are in thousandths of the product's base unit.
/// Duplicate rows are summed, not individually compared with inventory.
Map<String,int> saleDemandByProduct(Iterable<Map<String,dynamic>> rows) {
  final result=<String,int>{};
  for(final row in rows) {
    final id=row['productId'] as String;
    final base=orderBaseMilli(row['quantityMilli'] as int,row['factorMilli'] as int);
    result[id]=orderGross([result[id]??0,base]);
  }
  return result;
}
String stockQuantity(int milli) {
  if(milli<0)return '-'+stockQuantity(-milli);
  final whole=milli~/1000, tail=(milli%1000).toString().padLeft(3,'0').replaceFirst(RegExp(r'0+$'),'');
  return tail.isEmpty?'$whole':'$whole.$tail';
}

class SaleStockLimit implements Exception {
  const SaleStockLimit(this.product,this.requested,this.available,this.unit);
  final String product,unit;
  final int requested,available;
  @override
  String toString() => 'SALE_STOCK_LIMIT: $product: tổng bán ${stockQuantity(requested)} $unit, tồn kho chỉ còn ${stockQuantity(available)} $unit.';
}

void requireSaleStock(Map<String,int> demand, Map<String,int> stock,
    {required String Function(String) name,required String Function(String) unit}) {
  for(final e in demand.entries) {
    final current=stock[e.key]??0;
    final available=current<0?0:current;
    if(e.value>available) throw SaleStockLimit(name(e.key),e.value,available,unit(e.key));
  }
}
