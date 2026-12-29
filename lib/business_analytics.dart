import 'dart:math' as math;
import 'dashboard_metrics.dart';
import 'internal_use.dart';

enum ReportGranularity { day, week, month, quarter, year, custom }
DateTime civil(DateTime d)=>DateTime(d.year,d.month,d.day);
DateTime addDays(DateTime d,int n)=>DateTime(d.year,d.month,d.day+n);
int civilDays(DateTime a,DateTime b)=>DateTime.utc(b.year,b.month,b.day).difference(DateTime.utc(a.year,a.month,a.day)).inDays;
String dayLabel(DateTime d)=>'${d.day}/${d.month}';
String dateLabel(DateTime d)=>'${dayLabel(d)}/${d.year}';
class ReportRange {
  const ReportRange(this.start,this.end); // end exclusive, local civil date
  final DateTime start,end;
  bool contains(DateTime d)=>!d.isBefore(start)&&d.isBefore(end);
  int get days=>civilDays(start,end);
  String get label=>days==1?dateLabel(start):'${dateLabel(start)} – ${dateLabel(addDays(end,-1))}';
}
DateTime periodStart(DateTime d,ReportGranularity g){
  switch(g){
    case ReportGranularity.day:case ReportGranularity.custom:return civil(d);
    case ReportGranularity.week:return addDays(civil(d),1-d.weekday);
    case ReportGranularity.month:return DateTime(d.year,d.month);
    case ReportGranularity.quarter:return DateTime(d.year,((d.month-1)~/3)*3+1);
    case ReportGranularity.year:return DateTime(d.year);
  }
}
DateTime shiftPeriod(DateTime d,ReportGranularity g,int n){
  switch(g){
    case ReportGranularity.day:case ReportGranularity.custom:return addDays(d,n);
    case ReportGranularity.week:return addDays(d,n*7);
    case ReportGranularity.month:return DateTime(d.year,d.month+n);
    case ReportGranularity.quarter:return DateTime(d.year,d.month+n*3);
    case ReportGranularity.year:return DateTime(d.year+n);
  }
}
DateTime earlier(DateTime a,DateTime b)=>a.isBefore(b)?a:b;
DateTime later(DateTime a,DateTime b)=>a.isAfter(b)?a:b;
class ReportPlan {
  ReportPlan(this.range,this.previous,this.buckets,this.labels);
  final ReportRange range,previous;
  final List<ReportRange> buckets;
  final List<String> labels;
  factory ReportPlan.create(ReportGranularity g,DateTime anchor,DateTime now,{ReportRange? custom}){
    final tomorrow=addDays(civil(now),1);
    if(g==ReportGranularity.custom&&custom!=null){
      final r=ReportRange(custom.start,earlier(custom.end,tomorrow));
      final prev=ReportRange(addDays(r.start,-r.days),r.start);
      final mode=r.days<=14?ReportGranularity.day:r.days<=90?ReportGranularity.week:r.days<=365?ReportGranularity.month:ReportGranularity.year;
      final buckets=<ReportRange>[],labels=<String>[];
      for(var cursor=periodStart(r.start,mode);cursor.isBefore(r.end);cursor=shiftPeriod(cursor,mode,1)){
        final b=ReportRange(later(cursor,r.start),earlier(shiftPeriod(cursor,mode,1),r.end));
        buckets.add(b);labels.add(bucketLabel(b.start,mode));
      }
      return ReportPlan(r,prev,buckets,labels);
    }
    final start=periodStart(anchor,g),fullEnd=shiftPeriod(start,g,1),end=earlier(fullEnd,tomorrow);
    final r=ReportRange(start,end),pstart=shiftPeriod(start,g,-1);
    // For an unfinished current period compare the same elapsed civil days.
    final pend=end==fullEnd?start:earlier(start,addDays(pstart,r.days));
    final count=switch(g){ReportGranularity.day=>7,ReportGranularity.week=>8,ReportGranularity.month=>6,ReportGranularity.quarter=>4,ReportGranularity.year=>5,ReportGranularity.custom=>7};
    final buckets=<ReportRange>[],labels=<String>[];
    for(var i=1-count;i<=0;i++){
      final b=shiftPeriod(start,g,i);
      buckets.add(ReportRange(b,i==0?end:shiftPeriod(b,g,1)));
      labels.add(bucketLabel(b,g));
    }
    return ReportPlan(r,ReportRange(pstart,pend),buckets,labels);
  }
}
String bucketLabel(DateTime d,ReportGranularity g)=>switch(g){
  ReportGranularity.month=>'${d.month}/${d.year.toString().substring(2)}',
  ReportGranularity.quarter=>'Q${(d.month-1)~/3+1}/${d.year.toString().substring(2)}',
  ReportGranularity.year=>'${d.year}',
  _=>dayLabel(d),
};
class BusinessTotals {
  int revenue=0,cost=0,expenses=0,adjustment=0,orders=0,unidentifiedCustomers=0;
  final internalUse=InternalUseTotals();
  int get personalUse=>internalUse.total;
  int get afterPersonalUse=>profit-personalUse;
  final customerIds=<String>{};
  int get profit=>revenue-cost-expenses+adjustment;
  double? get margin=>revenue>0?profit/revenue*100:null;
}
class ProductPerformance {
  ProductPerformance(this.id,this.name,this.unit);
  final String id,name,unit;
  int revenue=0,cost=0,quantityMilli=0;
  bool quantityKnown=true,costKnown=true;
  int get profit=>revenue-cost;
  double? get margin=>revenue>0&&costKnown?profit/revenue*100:null;
}
enum ProductRank { revenue, profit, quantity, margin }
class BusinessReport {
  BusinessReport(this.total,this.products);
  final BusinessTotals total;
  final List<ProductPerformance> products;
  List<ProductPerformance> ranked(ProductRank rank,{String? unit}){
    final rows=products.where((p)=>switch(rank){
      ProductRank.quantity=>p.quantityKnown&&p.unit==unit,
      ProductRank.profit=>p.costKnown,
      ProductRank.margin=>p.margin!=null,
      _=>true,
    }).toList();
    num score(ProductPerformance p)=>switch(rank){ProductRank.revenue=>p.revenue,ProductRank.profit=>p.profit,ProductRank.quantity=>p.quantityMilli,ProductRank.margin=>p.margin!};
    rows.sort((a,b){final n=score(b).compareTo(score(a));return n==0?a.name.compareTo(b.name):n;});
    return rows;
  }
}
List<Map> rowLines(Map r)=>(r['lines'] is List?r['lines'] as List:const []).whereType<Map>().toList();
String clean(dynamic v)=>'${v??''}'.trim();

/// Recognize monthly expenses by their assigned calendar days; integer
/// cumulative allocation guarantees that full-month sum equals the original.
int expenseInRange(Map r,ReportRange range,DateTime? Function(dynamic) dateOf){
  final key=clean(r['periodKey']),n=amount(r['amountVnd']);
  if(RegExp(r'^\d{4}-\d{2}$').hasMatch(key)){
    final start=DateTime.tryParse('$key-01');
    if(start==null)return 0;
    final end=DateTime(start.year,start.month+1);
    final left=later(range.start,start),right=earlier(range.end,end);
    if(!left.isBefore(right))return 0;
    final days=civilDays(start,end);
    return (n*civilDays(start,right)~/days)-(n*civilDays(start,left)~/days);
  }
  final day=DateTime.tryParse(key)??dateOf(r['createdAt']);
  return day!=null&&range.contains(day)?n:0;
}
BusinessReport businessReport(Iterable<Map<String,dynamic>> rows,ReportRange range,DateTime? Function(dynamic) dateOf,{Map<String,Map<String,dynamic>> catalog=const {}}){
  final total=BusinessTotals(),products=<String,ProductPerformance>{};
  for(final r in rows){
    if(r['status']!='posted')continue;
    final kind=r['kind'];
    if(kind=='expense'){total.expenses+=expenseInRange(r,range,dateOf);continue;}
    final at=dateOf(r['createdAt']);if(at==null||!range.contains(at))continue;
    final lines=rowLines(r),summary=r['summary'];
    if(kind=='internalUse'){total.internalUse.add(r);continue;}
    if(kind=='sale'){
      total.orders++;
      final customer=clean(r['counterpartyId']);if(customer.isNotEmpty){total.customerIds.add(customer);}else{total.unidentifiedCustomers++;}
      final gross=summary is Map&&summary['grossVnd'] is num?amount(summary['grossVnd']):lines.fold<int>(0,(n,l)=>n+amount(l['total']));
      total.revenue+=gross+amount(r['surchargeVnd'])-amount(r['discountVnd']);
      total.cost+=summary is Map&&summary['cogsVnd'] is num?amount(summary['cogsVnd']):lines.fold<int>(0,(n,l)=>n+amount(l['cogsVnd']));
    }else if(kind=='saleReturn'){
      total.revenue-=amount(r['refundVnd']);total.cost-=amount(r['cogsReversedVnd']);
    }else if(kind=='purchaseReturn'){
      total.adjustment+=amount(r['profitAdjustmentVnd']);continue;
    }else{continue;}
    final gross=lines.fold<int>(0,(n,l)=>n+amount(l['total']));
    final discount=amount(r['discountVnd']);var assigned=0;
    for(var i=0;i<lines.length;i++){
      final l=lines[i],id=clean(l['productId']),name=clean(l['productName']);
      final part=i==lines.length-1?discount-assigned:gross==0?0:discount*amount(l['total'])~/gross;
      if(kind=='sale')assigned+=part;
      if(id.isEmpty&&name.isEmpty)continue;
      final master=catalog[id],unit=clean(master?['baseUnit']);
      final knownBase=unit.isNotEmpty&&l['baseMilli'] is num;
      final p=products.putIfAbsent(id.isEmpty?'legacy:$name':id,()=>ProductPerformance(id,name.isNotEmpty?name:clean(master?['name']).isNotEmpty?clean(master?['name']):id,unit));
      if(!knownBase)p.quantityKnown=false;
      if(kind=='sale'){
        p.revenue+=amount(l['total'])-part;
        if(l['cogsVnd'] is! num)p.costKnown=false;
        p.cost+=amount(l['cogsVnd']);
        if(knownBase)p.quantityMilli+=amount(l['baseMilli']);
      }else{
        p.revenue-=amount(l['refundVnd']);
        if(l['cogsReversedVnd'] is! num)p.costKnown=false;
        p.cost-=amount(l['cogsReversedVnd']);
        if(knownBase)p.quantityMilli-=amount(l['baseMilli']);
      }
    }
  }
  return BusinessReport(total,products.values.toList());
}
class CashFlow {
  int incoming=0,outgoing=0;
  int get net=>incoming-outgoing;
  void add(int delta){if(delta>=0){incoming+=delta;}else{outgoing-=delta;}}
}
class CashReport {
  final total=CashFlow();
  final byPerson=<String,CashFlow>{'Tuấn':CashFlow(),'Uyên':CashFlow()};
}
CashReport cashReport(Iterable<Map<String,dynamic>> rows,ReportRange range,DateTime? Function(dynamic) dateOf,String? Function(dynamic) person){
  final result=CashReport();
  for(final r in rows){
    final at=dateOf(r['at']);if(at==null||!range.contains(at)||clean(r['source']).isEmpty||r['kind']=='transfer'||r['delta'] is! num)continue;
    final delta=amount(r['delta']);result.total.add(delta);
    final name=person(r['actor'])??'Chưa rõ người thực hiện';
    result.byPerson.putIfAbsent(name,()=>CashFlow()).add(delta);
  }
  return result;
}
class CapitalSnapshot {
  const CapitalSnapshot(this.cash,this.inventory,this.receivable,this.payable);
  final int cash,inventory,receivable,payable;
  int get net=>cash+inventory+receivable-payable;
  List<int> get positiveSlices=>[math.max(0,cash),math.max(0,inventory),math.max(0,receivable)];
  factory CapitalSnapshot.fromRows(Iterable<Map<String,dynamic>> funds,Iterable<Map<String,dynamic>> stock,Map<String,Map<String,dynamic>> debts)=>CapitalSnapshot(
    funds.fold(0,(n,r)=>n+amount(r['balance'])),stock.fold(0,(n,r)=>n+amount(r['valueVnd'])),
    debts.entries.where((e)=>e.key.startsWith('customer_')).fold(0,(n,e)=>n+amount(e.value['balanceVnd'])),
    debts.entries.where((e)=>e.key.startsWith('supplier_')).fold(0,(n,e)=>n+amount(e.value['balanceVnd'])));
}
double? percentChange(int current,int previous)=>previous>0?(current-previous)/previous*100:null;
