// Read-only statements. The posted balance and per-invoice due remain authoritative.
int debtAmount(dynamic value) => value is num ? value.toInt() : 0;
class DebtEvent {
  const DebtEvent(this.id,this.data,this.date,this.increase,this.reduction,this.cash);
  final String id;
  final Map<String,dynamic> data;
  final DateTime? date;
  final int increase,reduction,cash;
  int get delta=>increase-reduction;
  String get kind=>'${data['kind']}';
  String get label=>switch(kind){
    'sale'=>'Bán hàng đã giao','purchase'=>'Nhập hàng',
    'collect'=>'Khách trả tiền','paySupplier'=>'Trả nhà cung cấp',
    'saleReturn'=>'Khách trả hàng','purchaseReturn'=>'Trả hàng NCC',_=>'Giao dịch'
  };
  String get reference=>'${data['receiptNo']??data['relatedId']??id}';
  static DebtEvent? from(String id,Map<String,dynamic> row,bool customer,DateTime? date){
    if(row['status']!='posted')return null;
    final kind=row['kind'], invoice=customer?'sale':'purchase',
      payment=customer?'collect':'paySupplier', returns=customer?'saleReturn':'purchaseReturn';
    final paid=debtAmount(row['paidVnd']);
    if(kind==invoice){
      final summary=row['summary'], lines=(row['lines'] as List? ?? const []).whereType<Map>();
      final gross=summary is Map&&summary['grossVnd'] is num?debtAmount(summary['grossVnd']):lines.fold<int>(0,(a,l)=>a+debtAmount(l['total']));
      final total=customer?gross+debtAmount(row['surchargeVnd'])-debtAmount(row['discountVnd']):gross+debtAmount(row['feeVnd'])-debtAmount(row['discountVnd']);
      // The original paid amount is immutable after later settlements.
      return DebtEvent(id,row,date,total,paid,paid);
    }
    if(kind==payment)return DebtEvent(id,row,date,0,paid,paid);
    if(kind==returns){
      final cashRefund=debtAmount(row['cashRefundVnd']);
      final reduction=row['dueReductionVnd'] is num?debtAmount(row['dueReductionVnd']):debtAmount(row['refundVnd'])-cashRefund;
      return DebtEvent(id,row,date,0,reduction,-cashRefund);
    }
    return null;
  }
}
class DebtStatement {
  DebtStatement(Iterable<DebtEvent> source,{DateTime? from,DateTime? through}){
    final end=through==null?null:DateTime(through.year,through.month,through.day+1);
    for(final event in source){
      ledgerTotal+=event.delta;
      if(event.date==null){undated++;if(from!=null||end!=null)continue;}
      if(from!=null&&event.date!=null&&event.date!.isBefore(from)){opening+=event.delta;continue;}
      if(end!=null&&event.date!=null&&!event.date!.isBefore(end))continue;
      events.add(event); increase+=event.increase;
      if(event.kind=='saleReturn'||event.kind=='purchaseReturn')returnReduction+=event.reduction;
      else paid+=event.reduction;
      cash+=event.cash;
    }
    events.sort((a,b){
      final cmp=(a.date??DateTime(0)).compareTo(b.date??DateTime(0));
      return cmp==0?a.id.compareTo(b.id):cmp;
    });
  }
  final events=<DebtEvent>[];
  int opening=0,increase=0,paid=0,returnReduction=0,cash=0,ledgerTotal=0,undated=0;
  int get closing=>opening+increase-paid-returnReduction;
}
String debtCsvCell(String value){
  final t=value.trimLeft();
  if(RegExp(r'^[=+\-@]').hasMatch(t)||RegExp(r'^[\t\r\n]').hasMatch(value))value="'$value";
  return '"${value.replaceAll('"','""')}"';
}
String debtStatementCsv(String name, String phone,DebtStatement statement,int current,String period,bool cached,String Function(DateTime?) date,{String Function(dynamic)? actorLabel}){
  final output=StringBuffer('\uFEFF');
  void row(List<Object> values)=>output.writeln(values.map((x)=>x is num?'$x':debtCsvCell('$x')).join(','));
  row(['Đối tác',name]);row(['Điện thoại',phone.isEmpty?'':"'$phone"]);row(['Kỳ theo ngày ghi sổ',period]);
  row(['Nguồn',cached?'Dữ liệu đệm':'Máy chủ']);row(['Nợ đầu kỳ',statement.opening]);
  row(['Phát sinh tiền hàng',statement.increase]);row(['Đã thanh toán',statement.paid]);row(['Giảm nợ do trả hàng',statement.returnReduction]);row(['Nợ cuối kỳ tính theo sổ',statement.closing]);row(['Công nợ hiện tại',current]);
  row(['Chênh lệch đối chiếu toàn bộ',current-statement.ledgerTotal]);row(['Giao dịch thiếu ngày',statement.undated]);
  row(['Ngày ghi sổ','Giao dịch','Mã phiếu','Phát sinh','Giảm nợ','Dòng tiền thu/trả','Nợ lũy kế','Ghi chú','Người ghi']);
  var running=statement.opening;
  for(final e in statement.events){running+=e.delta;row([date(e.date),e.label,e.reference,e.increase,e.reduction,e.cash,running,'${e.data['note']??e.data['reason']??''}',actorLabel?.call(e.data['createdBy'])??'${e.data['createdBy']??''}']);}
  return output.toString().replaceAll('\n','\r\n');
}
