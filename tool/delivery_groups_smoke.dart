import 'dart:io';
import '../lib/customer_groups.dart';
import '../lib/sales_report.dart';
import '../lib/pending_order_summary.dart';
import '../lib/pending_order_xlsx.dart';

void check(bool ok,String label){if(!ok)throw StateError(label);}
void main(List<String> args){
  final now=DateTime(2026,12,30);
  SaleRow row(String id,String name,String snapshot,Map<String,dynamic> customer,{String status='pending',int q=500,String note=''})=>SaleRow(id,{
    'counterpartyId':id.startsWith('a')?'a':id,'counterpartyName':name,'counterpartyGroup':snapshot,'status':status,'grossVnd':120000,
    'lines':[{'productId':'fish','productName':'Cá thu','quantityMilli':q,'unit':'kg','note':note}]
  },customer,(_)=>null);
  final rows=[
    row('b','B','Khu B',{}),
    row('z','Z','',{}),
    row('a1','A','Khu B',{'group':'khu a'},note:'Làm sạch'),
    row('a2','A','Khu B',{'group':'Khu A'},q:1000,note:'Làm sạch'),
    row('old','C','Khu B',{'group':'Khu A'},status:'confirmed'),
    row('d','D','Ngoại viện',{}),
  ];
  check(resolveCustomerGroup({'group':'Khu A'},'Khu A','Khu B')=='Khu B','old customer group edit');
  check(resolveCustomerGroup({'group':'Khu B'},null,'Khu A')=='Khu B','no unintended edit');
  var conflict=false;
  try{resolveCustomerGroup({'group':'Khu B'},'Khu A','Ngoại viện');}on StateError{conflict=true;}
  check(conflict,'prevent concurrent overwrite');
  check(rows[2].group=='Khu A'&&rows[4].group=='Khu B','pending live group / confirmed snapshot');
  check(activeCustomerGroup({}, {'counterpartyGroup':'Khu B'})=='Khu B','legacy snapshot fallback');
  check(activeCustomerGroup({'group':''},{'counterpartyGroup':'Khu B'})==unassignedCustomerGroup,'explicit unassignment');
  final summaries=pendingSummaries(rows);
  check(summaries.map((s)=>s.group).join('|')=='Khu A|Khu B|Ngoại viện|Chưa phân nhóm','group order');
  check(summaries.first.items=='1,5 kg Cá thu (Làm sạch)','merge same customer and note');
  final copy=groupedPendingText(summaries,cached:false,localLabel:(_)=>'');
  check(copy.startsWith('KHU A — 1 khách\nA: 1,5 kg Cá thu (Làm sạch)')&&copy.indexOf('KHU B')<copy.indexOf('NGOẠI VIỆN'),'copy groups');
  final csv=salesCsv(rows,now,(_)=>'',cached:false,actorLabel:(_)=>'');
  check(csv.contains('"Nhóm khách"')&&csv.indexOf('"a1"')<csv.indexOf('"b"'),'CSV sorted');
  final split=pendingSummaries([row('a1','A','Khu A',{}),row('a2','A','Khu B',{})]);
  check(split.length==2,'legacy same customer in distinct groups');
  final dir=Directory(args.single)..createSync(recursive:true);
  File('${dir.path}/pending.xlsx').writeAsBytesSync(pendingOrdersXlsx(summaries,cached:false,localLabel:(_)=>''));
  File('${dir.path}/sales.xlsx').writeAsBytesSync(groupedSalesXlsx(rows,now,cached:false,localLabel:(_)=>''));
  print('Delivery groups smoke: PASS (11 checks)');
}
