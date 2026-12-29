/// Personal withdrawals are not sales or cash expenses. Preserve reserved stock.
const internalUseReasons=['Gia đình sử dụng','Biếu tặng người nhà'];

/// Separate personal consumption and gifts without counting either twice.
class InternalUseTotals {
  int family=0,gifts=0,other=0;
  int get total=>family+gifts+other;
  void add(Map row){
    final cost=(row['inventoryValueRemovedVnd'] as num?)?.toInt()??0;
    if(row['reason']==internalUseReasons[0]){family+=cost;}
    else if(row['reason']==internalUseReasons[1]){gifts+=cost;}
    else{other+=cost;}
  }
}

/// Authoritative rejection after checking that this request has not posted.
class InternalUseRejected implements Exception {
  const InternalUseRejected(this.message);
  final String message;
  @override String toString()=>message;
}
int internalUseCost(int value,int physical,int quantity,int available){
  if(value<0||physical<=0||quantity<=0||quantity>physical||quantity>available){
    throw StateError('Số lượng xuất vượt tồn có thể sử dụng.');
  }
  // Exact integer weighted-average value, rounded to nearest VND.
  if(quantity==physical)return value;
  return ((BigInt.from(value)*BigInt.from(quantity)+BigInt.from(physical~/2))~/BigInt.from(physical)).toInt();
}
