import 'sales_report.dart';
enum SaleSort { priority, newest, value }
int compareSaleRows(SaleRow a,SaleRow b,DateTime now,SaleSort sort){
  int cmp=0;
  switch(sort){
    case SaleSort.priority:
      int priority(SaleRow row)=>row.overdue(now)?0:row.pending?1:row.delivered?2:row.cancelled?3:4;
      cmp=priority(a).compareTo(priority(b));
      if(cmp==0&&a.pending&&b.pending){
        cmp=(a.scheduled??DateTime(9999)).compareTo(b.scheduled??DateTime(9999));
      }else if(cmp==0){
        cmp=(b.confirmed??b.created??DateTime(2000)).compareTo(a.confirmed??a.created??DateTime(2000));
      }
      break;
    case SaleSort.newest:
      cmp=(b.created??DateTime(2000)).compareTo(a.created??DateTime(2000));break;
    case SaleSort.value:
      cmp=b.total.compareTo(a.total);break;
  }
  return cmp==0?a.id.compareTo(b.id):cmp;
}

enum DebtSort { amount, oldest, name }
class DebtAge {
  const DebtAge(this.openCount,this.oldest,this.undated);
  final int openCount,undated;
  final DateTime? oldest;
  int? days(DateTime now){
    if(oldest==null)return null;
    final a=DateTime.utc(oldest!.year,oldest!.month,oldest!.day);
    final b=DateTime.utc(now.year,now.month,now.day);
    final n=b.difference(a).inDays;
    return n<0?0:n;
  }
}
/// Age is days since the oldest still-open posted document, not a contractual due date.
Map<String,DebtAge> debtAges(Iterable<Map<String,dynamic>> rows,bool customer,DateTime? Function(dynamic) dateOf){
  final result=<String,DebtAge>{};
  for(final r in rows){
    if(r['status']!='posted'||r['kind']!=(customer?'sale':'purchase')||r['dueVnd'] is! num||(r['dueVnd'] as num)<=0)continue;
    final id='${r['counterpartyId']??''}';if(id.isEmpty)continue;
    final old=result[id], date=dateOf(r['createdAt']);
    final previous=old?.oldest;
    final oldest=date==null?previous:previous==null||date.isBefore(previous)?date:previous;
    result[id]=DebtAge((old?.openCount??0)+1,oldest,(old?.undated??0)+(date==null?1:0));
  }
  return result;
}
int compareDebts(String a,String b,int amountA,int amountB,DebtAge? ageA,DebtAge? ageB,DebtSort sort){
  int cmp=0;
  switch(sort){
    case DebtSort.amount:cmp=amountB.compareTo(amountA);break;
    case DebtSort.oldest:
      cmp=(ageA?.oldest??DateTime(9999)).compareTo(ageB?.oldest??DateTime(9999));
      if(cmp==0)cmp=amountB.compareTo(amountA);break;
    case DebtSort.name:cmp=a.compareTo(b);break;
  }
  return cmp==0?a.compareTo(b):cmp;
}
