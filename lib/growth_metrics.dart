import 'dashboard_metrics.dart';

String monthKey(DateTime d)=>'${d.year}-${d.month.toString().padLeft(2,'0')}';

class GrowthMonth {
  GrowthMonth(this.key);
  final String key;
  int revenue=0,cost=0,expenses=0,adjustment=0,orders=0;
  int get profit=>revenue-cost-expenses+adjustment;
}
class GrowthSummary {
  GrowthSummary(this.months,this.products);
  final List<GrowthMonth> months;
  final Map<String,int> products;
  int get revenue=>months.fold(0,(n,m)=>n+m.revenue);
  int get cost=>months.fold(0,(n,m)=>n+m.cost);
  int get expenses=>months.fold(0,(n,m)=>n+m.expenses);
  int get adjustment=>months.fold(0,(n,m)=>n+m.adjustment);
  int get profit=>revenue-cost-expenses+adjustment;
  int get orders=>months.fold(0,(n,m)=>n+m.orders);
}

GrowthSummary summarizeGrowth(Iterable<Map<String,dynamic>> rows,DateTime now,int count,DateTime? Function(dynamic) dateOf){
  final byMonth={for(var i=count-1;i>=0;i--)monthKey(DateTime(now.year,now.month-i)):GrowthMonth(monthKey(DateTime(now.year,now.month-i)))};
  final products=<String,int>{};
  for(final r in rows){
    if(r['status']!='posted')continue;
    final date=dateOf(r['createdAt']);
    final kind=r['kind'];
    if(kind=='expense'){
      final period='${r['periodKey']??''}';
      final key=period.length>=7?period.substring(0,7):date==null?'':monthKey(date);
      final m=byMonth[key];if(m!=null)m.expenses+=amount(r['amountVnd']);
      continue;
    }
    if(date==null)continue;
    final m=byMonth[monthKey(date)];if(m==null)continue;
    if(kind=='sale'){
      m.orders++;
      final lines=(r['lines'] is List?r['lines'] as List:const []).whereType<Map>();
      final summary=r['summary'];
      final gross=summary is Map&&summary['grossVnd'] is num?amount(summary['grossVnd']):lines.fold<int>(0,(n,l)=>n+amount(l['total']));
      final cost=summary is Map&&summary['cogsVnd'] is num?amount(summary['cogsVnd']):lines.fold<int>(0,(n,l)=>n+amount(l['cogsVnd']));
      m.revenue+=gross+amount(r['surchargeVnd'])-amount(r['discountVnd']);
      m.cost+=cost;
      for(final l in lines){final name='${l['productName']??l['productId']??'Không rõ'}';products[name]=(products[name]??0)+amount(l['total']);}
    }else if(kind=='saleReturn'){
      m.revenue-=amount(r['refundVnd']);m.cost-=amount(r['cogsReversedVnd']);
    }else if(kind=='purchaseReturn'){m.adjustment+=amount(r['profitAdjustmentVnd']);}
  }
  return GrowthSummary(byMonth.values.toList(),products);
}
