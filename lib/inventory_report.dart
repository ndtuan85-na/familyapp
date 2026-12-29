// Reconstruct quantities from posted documents, never from pending orders.
int stockInt(dynamic x)=>x is num?x.toInt():0;
class InventoryRow {
  int opening=0, purchased=0, sold=0, customerReturn=0, supplierReturn=0, internalUse=0, all=0;
  int get closing=>opening+purchased-sold+customerReturn-supplierReturn-internalUse;
}
class InventoryReport {
  final rows=<String,InventoryRow>{};
  int skipped=0;
  InventoryReport(Map<String,Map<String,dynamic>> documents,DateTime start,DateTime end,DateTime? Function(dynamic) dateOf){
    for(final entry in documents.entries){
      final d=entry.value,k=d['kind'];
      if(d['status']!='posted'||!['purchase','sale','saleReturn','purchaseReturn','internalUse'].contains(k))continue;
      final date=dateOf(d['createdAt']);
      if(date==null){skipped++;continue;}
      for(final l in (d['lines'] as List? ?? const []).whereType<Map>()){
        if(k=='saleReturn'&&l['restock']!=true)continue;
        final id='${l['productId']??''}';
        var q=stockInt(l['baseMilli']);
        if(q<=0 && (k=='saleReturn'||k=='purchaseReturn')){
          final original=documents['${d['originalId']}'];
          final lines=original?['lines']; final index=stockInt(l['index']);
          if(lines is List && index>=0 && index<lines.length && lines[index] is Map){
            final source=lines[index] as Map;
            if(source['productId']==l['productId']){
              final n=BigInt.from(stockInt(l['quantityMilli']))*BigInt.from(stockInt(source['factorMilli']));
              if(n%BigInt.from(1000)==BigInt.zero)q=(n~/BigInt.from(1000)).toInt();
            }
          }
        }
        if(id.isEmpty||q<=0){skipped++;continue;}
        final r=rows.putIfAbsent(id,InventoryRow.new);
        final delta=(k=='purchase'||k=='saleReturn')?q:-q;
        r.all+=delta;
        if(date.isBefore(start)){r.opening+=delta;continue;}
        if(!date.isBefore(end))continue;
        if(k=='purchase')r.purchased+=q;
        if(k=='sale')r.sold+=q;
        if(k=='saleReturn')r.customerReturn+=q;
        if(k=='purchaseReturn')r.supplierReturn+=q;
        if(k=='internalUse')r.internalUse+=q;
      }
    }
  }
}
