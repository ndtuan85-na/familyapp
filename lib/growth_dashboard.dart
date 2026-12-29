import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'business_analytics.dart';
import 'family_names.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'growth_charts.dart';
import 'v2_api.dart';
import 'cloud_sync.dart';
import 'dashboard_metrics.dart';
import 'money_input.dart';
import 'business_controls.dart';
import 'balance_screen.dart';
import 'inventory_report_screen.dart';

class GrowthDashboard extends StatefulWidget {
  const GrowthDashboard({super.key});
  @override State<GrowthDashboard> createState()=>_GrowthDashboardState();
}
class _GrowthDashboardState extends State<GrowthDashboard>{
  late final owner=CloudSync.instance.currentUser?.uid;
  late final household=CloudSync.instance.householdId;
  late final stream=FamilyApi.collection('documents').snapshots(includeMetadataChanges:true);

  Future<void> editTarget(String key, Map<String,dynamic> old) async {
    final fields=['revenue','profit','orders'];
    final cs=[for(final f in fields)MoneyController(text:(amount(old[f])==0?'':moneyText(old[f])))];
    final result=await showDialog<Map<String,int>>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Mục tiêu tháng $key'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        for(var i=0;i<fields.length;i++) ...[Text(['Doanh thu (đ)','Lợi nhuận (đ)','Số đơn giao'][i]),TextField(controller:cs[i],keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()])],
        const Text('Để trống hoặc nhập 0 nếu chưa đặt mục tiêu.')
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,{for(var i=0;i<fields.length;i++)fields[i]:int.tryParse(cs[i].text.replaceAll('.',''))??0}),child:const Text('Lưu'))]));
    for(final c in cs)c.dispose();
    if(result!=null&&owner==CloudSync.instance.currentUser?.uid&&household==CloudSync.instance.householdId){
      try{await FamilyApi.collection('growthTargets').doc(key).set({...result,'actor':owner,'at':FieldValue.serverTimestamp()});}
      catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Không lưu được mục tiêu: $e')));}
    }
  }
  final sync=CloudSync.instance;
  ReportGranularity mode=ReportGranularity.month;
  DateTime anchor=civil(DateTime.now());
  late ReportPlan plan=ReportPlan.create(mode,anchor,DateTime.now());
  late Stream<QuerySnapshot<Map<String,dynamic>>> cashStream=_makeCashStream();
  late final catalogStream=FamilyApi.collection('products').snapshots(includeMetadataChanges:true);
  late final fundStream=FamilyApi.collection('cashFunds').snapshots(includeMetadataChanges:true);
  late final stockStream=FamilyApi.collection('stock').snapshots(includeMetadataChanges:true);
  late final debtStream=FamilyApi.collection('balances').snapshots(includeMetadataChanges:true);
  final sections=List.generate(6,(_)=>GlobalKey());
  ProductRank rank=ProductRank.revenue;
  String? quantityUnit;
  late String goalKey=monthKey(DateTime.now());
  String? targetKey;
  Stream<DocumentSnapshot<Map<String,dynamic>>>? targetStream;
  static const labels=['Ngày','Tuần','Tháng','Quý','Năm','Tùy chọn'];
  static const rankNames=['Doanh thu','Lợi nhuận gộp','Số lượng','Tỷ suất gộp'];
  static String monthKey(DateTime d)=>'${d.year}-${d.month.toString().padLeft(2,'0')}';
  DateTime? _date(dynamic value)=>value is Timestamp?value.toDate().toLocal():null;
  Stream<QuerySnapshot<Map<String,dynamic>>> _makeCashStream(){
    final first=earlier(plan.previous.start,plan.buckets.first.start);
    return FamilyApi.collection('cashJournal').where('at',isGreaterThanOrEqualTo:Timestamp.fromDate(first)).where('at',isLessThan:Timestamp.fromDate(plan.range.end)).snapshots(includeMetadataChanges:true);
  }
  void change(ReportGranularity g,DateTime next,{ReportRange? range}){
    setState((){mode=g;anchor=next;plan=ReportPlan.create(g,next,DateTime.now(),custom:range);cashStream=_makeCashStream();});
  }
  Future<void> choosePeriod()async{
    final today=civil(DateTime.now());
    if(mode==ReportGranularity.custom){
      final picked=await showDateRangePicker(context:context,firstDate:DateTime(2018),lastDate:today,initialDateRange:DateTimeRange(start:plan.range.start,end:addDays(plan.range.end,-1)));
      if(mounted&&picked!=null)change(mode,picked.end,range:ReportRange(picked.start,addDays(picked.end,1)));
    }else{
      final picked=await showDatePicker(context:context,firstDate:DateTime(2018),lastDate:today,initialDate:anchor);
      if(mounted&&picked!=null)change(mode,picked);
    }
  }
  Future<void> chooseMode(ReportGranularity g)async{
    if(g!=ReportGranularity.custom){change(g,civil(DateTime.now()));return;}
    final today=civil(DateTime.now());
    final picked=await showDateRangePicker(context:context,firstDate:DateTime(2018),lastDate:today,initialDateRange:DateTimeRange(start:DateTime(today.year,today.month),end:today));
    if(mounted&&picked!=null)change(g,picked.end,range:ReportRange(picked.start,addDays(picked.end,1)));
  }
  Widget panel(String title,List<Widget> children,{String? subtitle,Key? key})=>Card(
    key:key,margin:const EdgeInsets.only(bottom:14),color:Colors.white,
    shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xFFE0EAE8))),
    child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w800,color:ink)),
      if(subtitle!=null)...[const SizedBox(height:5),Text(subtitle,style:const TextStyle(fontSize:12,color:Colors.blueGrey))],
      const SizedBox(height:14),...children
    ])));
  Widget line(String name,String value,{Color? color,Color? dot,bool bold=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
    if(dot!=null)...[Padding(padding:const EdgeInsets.only(top:4),child:Icon(Icons.circle,color:dot,size:11)),const SizedBox(width:6)],
    Expanded(child:Text(name,style:TextStyle(fontWeight:bold?FontWeight.w700:FontWeight.w400))),const SizedBox(width:8),
    Flexible(child:Text(value,textAlign:TextAlign.right,style:TextStyle(fontWeight:FontWeight.w700,color:color??ink)))
  ]));
  String pct(double? n)=>n==null?'—':'${NumberFormat('0.#','vi_VN').format(n)}%';
  String qty(int n,String unit)=>'${NumberFormat('#,##0.###','vi_VN').format(n/1000)} $unit';
  String changeText(int current,int previous){
    final p=percentChange(current,previous);
    if(p==null)return previous==0&&current==0?'Kỳ trước chưa phát sinh':'Chênh lệch ${current-previous>0?'+':''}${fullMoney(current-previous)}';
    return '${p>0?'+':''}${pct(p)} so với kỳ trước';
  }
  Widget metric(String name,String value,Color color,IconData icon,{String? detail,Color? detailColor})=>Container(
    padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:color.withValues(alpha:.08),borderRadius:BorderRadius.circular(15),border:Border.all(color:color.withValues(alpha:.16))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Icon(icon,color:color,size:20),const SizedBox(height:7),
      Text(name,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600,color:ink)),const SizedBox(height:5),
      Text(value,style:TextStyle(fontSize:18,fontWeight:FontWeight.w800,color:color)),
      if(detail!=null)...[const SizedBox(height:5),Text(detail,style:TextStyle(fontSize:11,color:detailColor??Colors.blueGrey))]
    ]));
  Widget overview(BusinessTotals a,BusinessTotals b)=>panel('Tổng quan kết quả kinh doanh',[
    LayoutBuilder(builder:(context,c){
      final width=(c.maxWidth-8)/2;
      return Wrap(spacing:8,runSpacing:8,children:[
        for(final w in [
          metric('Doanh thu',fullMoney(a.revenue),revenueColor,Icons.trending_up,detail:changeText(a.revenue,b.revenue),detailColor:a.revenue>=b.revenue?profitColor:expenseColor),
          metric('Lợi nhuận tạm tính',fullMoney(a.profit),a.profit<0?expenseColor:profitColor,Icons.savings_outlined,detail:changeText(a.profit,b.profit),detailColor:a.profit>=b.profit?profitColor:expenseColor),
          metric('Giá vốn',fullMoney(a.cost),costColor,Icons.inventory_2_outlined),
          metric('Chi phí',fullMoney(a.expenses),expenseColor,Icons.receipt_long_outlined),
        ])SizedBox(width:c.maxWidth<235?c.maxWidth:width,child:w)
      ]);
    }),
    const SizedBox(height:8),const Divider(),
    line('Đơn đã giao','${a.orders}',color:orderColor,bold:true),
    line('Khách hàng đã mua (không trùng)','${a.customerIds.length}',bold:true),
    if(a.unidentifiedCustomers>0)Text('${a.unidentifiedCustomers} đơn chưa có mã khách hàng.',style:const TextStyle(fontSize:12,color:Colors.blueGrey)),
    line('Biên lợi nhuận tạm tính',pct(a.margin),color:a.profit<0?expenseColor:profitColor,bold:true),
    const Divider(),
    line('Gia đình ăn / sử dụng',fullMoney(a.internalUse.family),color:expenseColor),
    line('Biếu tặng người nhà',fullMoney(a.internalUse.gifts),color:expenseColor),
    if(a.internalUse.other!=0)line('Xuất dùng khác',fullMoney(a.internalUse.other),color:expenseColor),
    line('Tổng giá vốn xuất dùng',fullMoney(a.personalUse),color:expenseColor,bold:true),
    line('Lãi còn lại sau sử dụng / biếu',fullMoney(a.afterPersonalUse),color:a.afterPersonalUse<0?expenseColor:profitColor,bold:true),
    hint('Khoản rút hàng gia đình được theo dõi riêng; không ghi lại chi tiền và không làm thay đổi lợi nhuận kinh doanh.'),
    if(a.adjustment!=0)line('Điều chỉnh giá vốn trả NCC',fullMoney(a.adjustment)),
    Text('Kỳ so sánh: ${plan.previous.label}',style:const TextStyle(fontSize:12,color:Colors.blueGrey))
  ],key:sections[0],subtitle:plan.range.label);
  Widget goals(List<Map<String,dynamic>> documents){
    final now=DateTime.now(),keys=[for(var i=0;i<12;i++)monthKey(DateTime(now.year,now.month-i))];
    if(!keys.contains(goalKey))goalKey=keys.first;
    final month=DateTime.parse('$goalKey-01');
    final end=earlier(DateTime(month.year,month.month+1),addDays(civil(now),1));
    final m=businessReport(documents,ReportRange(month,end),_date).total;
    if(targetKey!=goalKey){targetKey=goalKey;targetStream=FamilyApi.collection('growthTargets').doc(goalKey).snapshots();}
    return StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(key:ValueKey(goalKey),stream:targetStream,builder:(context,t){
      final targets=t.data?.data()??{},actual=[m.revenue,m.profit,m.orders],names=['Doanh thu','Lợi nhuận tạm tính','Đơn đã giao'],keys2=['revenue','profit','orders'],colors=[revenueColor,profitColor,orderColor];
      return panel('Mục tiêu kinh doanh',[
        Row(children:[Expanded(child:DropdownButton<String>(isExpanded:true,value:goalKey,items:[for(final k in keys)DropdownMenuItem(value:k,child:Text('Tháng ${shortMonth(k)}'))],onChanged:(v){if(v!=null)setState(()=>goalKey=v);})),IconButton(tooltip:'Sửa mục tiêu',icon:const Icon(Icons.edit_outlined),onPressed:t.hasError||!t.hasData?null:()=>editTarget(goalKey,targets))]),
        if(t.hasError)const Text('Chưa đọc được mục tiêu. Kiểm tra mạng và quyền đồng bộ.')
        else if(!t.hasData)const LinearProgressIndicator()
        else for(var i=0;i<keys2.length;i++)...[
          line(names[i],amount(targets[keys2[i]])>0?pct(100*actual[i]/amount(targets[keys2[i]])):'Chưa đặt',color:colors[i],bold:true),
          Text(amount(targets[keys2[i]])>0?'${i==2?actual[i]:fullMoney(actual[i])} / ${i==2?amount(targets[keys2[i]]):fullMoney(amount(targets[keys2[i]]))}':'Thực tế: ${i==2?actual[i]:fullMoney(actual[i])}',style:const TextStyle(fontSize:12,color:Colors.blueGrey)),
          if(amount(targets[keys2[i]])>0)...[const SizedBox(height:6),LinearProgressIndicator(minHeight:8,borderRadius:BorderRadius.circular(8),backgroundColor:colors[i].withValues(alpha:.12),color:colors[i],value:(actual[i]/amount(targets[keys2[i]])).clamp(0.0,1.0).toDouble())],
          const SizedBox(height:10)
        ]
      ],subtitle:'Theo tháng đã chọn, độc lập với bộ lọc tổng quan.');
    });
  }
  bool cached(QuerySnapshot<Map<String,dynamic>> s)=>s.metadata.isFromCache||s.metadata.hasPendingWrites;
  bool known(QuerySnapshot<Map<String,dynamic>> s)=>!s.metadata.isFromCache||s.docs.isNotEmpty;
  Widget hint(String s)=>Padding(padding:const EdgeInsets.only(bottom:8),child:Text(s,style:const TextStyle(fontSize:12,color:Colors.blueGrey)));
  Widget cashPanels(QuerySnapshot<Map<String,dynamic>>? funds){
    final aliases=<String,String>{};
    if(funds!=null)for(final f in funds.docs){
      final id=clean(f.data()['owner']);
      final name=knownFamilyName([fundName(f.id,f.data(),alias:sync.personAlias(id))]);
      if(id.isNotEmpty&&name!=null)aliases[id]=name;
    }
    String? person(dynamic id)=>sync.personAlias(id)??aliases[clean(id)];
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(key:ValueKey('cash-${plan.range.label}-$mode'),stream:cashStream,builder:(context,j){
      if(j.hasError||!j.hasData||!known(j.data!))return Column(children:[
        panel('Dòng tiền kinh doanh',[j.hasError||j.hasData?const Text('Chưa xác minh được nhật ký quỹ.'):const LinearProgressIndicator()],key:sections[2]),
        panel('Thu chi của Tuấn và Uyên',[const Text('Đang chờ dữ liệu nhật ký quỹ.')],key:sections[3])
      ]);
      final rows=j.data!.docs.map((d)=>d.data()).toList();
      final current=cashReport(rows,plan.range,_date,person);
      final trend=plan.buckets.map((b)=>cashReport(rows,b,_date,person).total).toList();
      final max=math.max(1,math.max(current.total.incoming,current.total.outgoing));
      return Column(children:[
        panel('Dòng tiền kinh doanh',[
          if(cached(j.data!))hint('Dữ liệu đệm, chưa xác minh mới nhất.'),
          MonthlyBarChart(key:ValueKey('flow-${plan.range.label}-$mode'),months:plan.labels,rawLabels:true,detailPrefix:'Kỳ',series:[
            ChartSeries('Tiền thực thu',cashInColor,trend.map((m)=>m.incoming).toList()),
            ChartSeries('Tiền thực chi',cashOutColor,trend.map((m)=>m.outgoing).toList()),
          ]),
          const Divider(),
          line('Tổng thực thu trong kỳ',fullMoney(current.total.incoming),color:cashInColor),
          line('Tổng thực chi trong kỳ',fullMoney(current.total.outgoing),color:cashOutColor),
          line('Dòng tiền thuần',fullMoney(current.total.net),color:current.total.net<0?expenseColor:profitColor,bold:true),
          hint('Chỉ tính chứng từ có nhật ký quỹ; không tính điều chuyển nội bộ, vốn đầu kỳ và điều chỉnh thủ công.')
        ],key:sections[2],subtitle:plan.range.label),
        panel('Thu chi của Tuấn và Uyên',[
          for(final e in current.byPerson.entries)Container(
            margin:const EdgeInsets.only(bottom:10),padding:const EdgeInsets.all(12),
            decoration:BoxDecoration(border:Border.all(color:const Color(0xFFE0EAE8)),borderRadius:BorderRadius.circular(13)),
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Row(children:[CircleAvatar(radius:17,backgroundColor:e.key=='Tuấn'?revenueColor:costColor,foregroundColor:Colors.white,child:Text(e.key=='Tuấn'?'T':e.key=='Uyên'?'U':'?',style:const TextStyle(fontWeight:FontWeight.bold))),const SizedBox(width:8),Expanded(child:Text(e.key,style:const TextStyle(fontWeight:FontWeight.bold)))]),
              line('Tổng thu',fullMoney(e.value.incoming)),LinearProgressIndicator(value:e.value.incoming/max,minHeight:7,borderRadius:BorderRadius.circular(6),color:cashInColor,backgroundColor:const Color(0xFFEAF2EE)),
              line('Tổng chi',fullMoney(e.value.outgoing)),LinearProgressIndicator(value:e.value.outgoing/max,minHeight:7,borderRadius:BorderRadius.circular(6),color:costColor,backgroundColor:const Color(0xFFF4EEE3)),
              const Divider(),line('Thu trừ chi',fullMoney(e.value.net),color:e.value.net<0?expenseColor:profitColor,bold:true)
            ])),
          hint('Theo người thực hiện giao dịch (không phải chủ quỹ nhận tiền). Thu trừ chi không phải số dư quỹ.'),
          OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BusinessControls())),icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('Mở sổ quỹ và giao dịch'))
        ],key:sections[3],subtitle:plan.range.label)
      ]);
    });
  }
  Widget productsPanel(BusinessReport report,{bool catalogAvailable=true}){
    final units=report.products.where((p)=>p.quantityKnown).map((p)=>p.unit).where((v)=>v.isNotEmpty).toSet().toList()..sort();
    final unit=units.contains(quantityUnit)?quantityUnit:units.firstOrNull;
    final rows=report.ranked(rank,unit:unit).take(10).toList();
    num score(ProductPerformance p)=>switch(rank){ProductRank.revenue=>p.revenue,ProductRank.profit=>p.profit,ProductRank.quantity=>p.quantityMilli,ProductRank.margin=>p.margin!};
    String value(ProductPerformance p)=>switch(rank){ProductRank.revenue=>fullMoney(p.revenue),ProductRank.profit=>fullMoney(p.profit),ProductRank.quantity=>qty(p.quantityMilli,p.unit),ProductRank.margin=>pct(p.margin)};
    final max=rows.fold<num>(1,(n,p)=>math.max(n,score(p).abs()));
    return panel('Mặt hàng bán chạy',[
      DropdownButton<ProductRank>(isExpanded:true,value:rank,items:[for(final r in ProductRank.values)DropdownMenuItem(value:r,child:Text('Xếp theo ${rankNames[r.index]}'))],onChanged:(v){if(v!=null)setState(()=>rank=v);}),
      if(rank==ProductRank.quantity&&units.isNotEmpty)DropdownButton<String>(isExpanded:true,value:unit,items:[for(final u in units)DropdownMenuItem(value:u,child:Text('Đơn vị: $u'))],onChanged:(v)=>setState(()=>quantityUnit=v)),
      if(!catalogAvailable)hint('Danh mục hàng chưa xác minh; số lượng có thể chưa đầy đủ.'),
      if(rows.isEmpty)const Text('Chưa có dữ liệu phù hợp trong kỳ.'),
      for(var i=0;i<rows.length;i++)...[
        line('${i+1}. ${rows[i].name}',value(rows[i]),color:score(rows[i])<0?expenseColor:ink,bold:true),
        LinearProgressIndicator(minHeight:7,borderRadius:BorderRadius.circular(6),value:(score(rows[i]).abs()/max).clamp(0.0,1.0).toDouble(),color:score(rows[i])<0?expenseColor:i<3?revenueColor:costColor,backgroundColor:const Color(0xFFE9F0ED)),
        Padding(padding:const EdgeInsets.only(top:5,bottom:11),child:Text('Đã bán ròng: ${rows[i].quantityKnown?qty(rows[i].quantityMilli,rows[i].unit):'chưa rõ đơn vị'} · Lãi gộp: ${rows[i].costKnown?fullMoney(rows[i].profit):'chưa rõ giá vốn'}',style:const TextStyle(fontSize:12,color:Colors.blueGrey)))
      ],
      hint('Tiền hàng sau giảm giá, hoàn trả; không phân bổ phụ thu hoặc chi phí chung cho từng mặt hàng. Số lượng theo cùng đơn vị chuẩn. Lãi gộp chưa trừ chi phí chung.')
    ],key:sections[4],subtitle:plan.range.label);
  }
  Widget capitalPanel(QuerySnapshot<Map<String,dynamic>>? funds){
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stockStream,builder:(context,s)=>
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:debtStream,builder:(context,b){
        if(funds==null||!s.hasData||!b.hasData||s.hasError||b.hasError||!known(funds)||!known(s.data!)||!known(b.data!))return panel('Vốn đang nằm ở đâu?',[const Text('Chưa xác minh đầy đủ số dư quỹ, tồn kho và công nợ. Hãy kiểm tra mạng.')],key:sections[5],subtitle:'Số dư hiện tại, không theo kỳ đã lọc.');
        final capital=CapitalSnapshot.fromRows(funds.docs.map((d)=>d.data()),s.data!.docs.map((d)=>d.data()),{for(final d in b.data!.docs)d.id:d.data()});
        return panel('Vốn đang nằm ở đâu?',[
          if(cached(funds)||cached(s.data!)||cached(b.data!))hint('Dữ liệu đệm, chưa xác minh mới nhất.'),
          if(funds.docs.isEmpty)hint('Chưa thiết lập số dư đầu kỳ của quỹ. Tiền kinh doanh có thể chưa đầy đủ.'),
          CapitalDonut(slices:capital.positiveSlices),
          const SizedBox(height:10),
          line('Tiền kinh doanh',fullMoney(capital.cash),dot:capitalColors[0],color:capital.cash<0?expenseColor:ink),
          line('Giá trị hàng tồn (giá vốn)',fullMoney(capital.inventory),dot:capitalColors[1]),
          line('Khách hàng còn nợ',fullMoney(capital.receivable),dot:capitalColors[2]),
          const Divider(),
          line('Còn nợ nhà cung cấp',fullMoney(capital.payable),color:expenseColor),
          line('Tài sản kinh doanh ròng',fullMoney(capital.net),color:capital.net<0?expenseColor:profitColor,bold:true),
          if(capital.cash<0||capital.inventory<0||capital.receivable<0)hint('Biểu đồ chỉ vẽ khoản dương; khoản âm vẫn được tính trong tài sản ròng.'),
          hint('Ước tính bằng tiền trong quỹ + giá trị tồn kho + phải thu − phải trả NCC. Không bao gồm tài sản ngoài sổ. Hàng giữ chỗ vẫn thuộc tồn thực.'),
          Wrap(spacing:8,runSpacing:5,children:[OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const InventoryReportScreen())),icon:const Icon(Icons.inventory_2_outlined),label:const Text('Chi tiết tồn kho')),OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const BalanceScreen())),icon:const Icon(Icons.receipt_long_outlined),label:const Text('Chi tiết công nợ'))])
        ],key:sections[5],subtitle:'Số dư hiện tại • không theo bộ lọc ngày.');
      }));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Phân tích kinh doanh')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s){
    if(owner!=sync.currentUser?.uid||household!=sync.householdId)return const Center(child:Text('Phiên đăng nhập đã đổi'));
    if(s.hasError)return const Center(child:Text('Không đọc được dữ liệu. Kiểm tra mạng.'));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    if(!known(s.data!))return const Center(child:Text('Chưa có dữ liệu xác minh. Hãy kết nối mạng.'));
    final documents=s.data!.docs.map((d)=>d.data()).toList();
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:catalogStream,builder:(context,p){
      final catalog=<String,Map<String,dynamic>>{for(final d in p.data?.docs??[])d.id:d.data()};
      final report=businessReport(documents,plan.range,_date,catalog:catalog);
      final prior=businessReport(documents,plan.previous,_date).total;
      final trend=plan.buckets.map((b)=>businessReport(documents,b,_date).total).toList();
      return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:fundStream,builder:(context,f){
        return SingleChildScrollView(padding:const EdgeInsets.all(14),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:900),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(cached(s.data!))hint('Dữ liệu đệm, chưa xác nhận máy chủ.'),
          Wrap(spacing:6,runSpacing:3,children:[for(final g in ReportGranularity.values)ChoiceChip(label:Text(labels[g.index]),selected:mode==g,onSelected:(_)=>chooseMode(g))]),
          OutlinedButton.icon(onPressed:choosePeriod,icon:const Icon(Icons.date_range),label:Text(plan.range.label,textAlign:TextAlign.center)),
          const SizedBox(height:6),
          Wrap(spacing:6,runSpacing:2,children:[for(var i=0;i<sections.length;i++)ActionChip(label:Text(['Tổng quan','Tăng trưởng','Dòng tiền','Thu chi','Mặt hàng','Vốn & nợ'][i]),onPressed:(){final ctx=sections[i].currentContext;if(ctx!=null)Scrollable.ensureVisible(ctx,duration:const Duration(milliseconds:320),alignment:.03);})]),
          const SizedBox(height:12),
          overview(report.total,prior),
          panel('Tăng trưởng doanh thu và lợi nhuận',[
            TrendLineChart(key:ValueKey('trend-${plan.range.label}-$mode'),labels:plan.labels,series:[
              ChartSeries('Doanh thu',revenueColor,trend.map((m)=>m.revenue).toList()),
              ChartSeries('Giá vốn',costColor,trend.map((m)=>m.cost).toList()),
              ChartSeries('Lợi nhuận',profitColor,trend.map((m)=>m.profit).toList()),
            ]),
            const Divider(),line('Doanh thu',changeText(report.total.revenue,prior.revenue),color:report.total.revenue>=prior.revenue?profitColor:expenseColor),
            line('Lợi nhuận',changeText(report.total.profit,prior.profit),color:report.total.profit>=prior.profit?profitColor:expenseColor),
            hint('Chạm từng điểm để xem số liệu. Kỳ đang diễn ra so với số ngày tương ứng kỳ trước; không tính % nếu kỳ trước bằng 0 hoặc âm.')
          ],key:sections[1],subtitle:'${mode==ReportGranularity.custom?'Trong khoảng đã chọn':'Xu hướng ${plan.buckets.length} kỳ gần nhất'} · k = nghìn, tr = triệu, tỷ'),
          panel('Số đơn đã giao',[MonthlyBarChart(key:ValueKey('orders-${plan.range.label}-$mode'),months:plan.labels,rawLabels:true,detailPrefix:'Kỳ',series:[ChartSeries('Đơn đã giao',orderColor,trend.map((m)=>m.orders).toList())],money:false)],subtitle:'Đơn đã ghi sổ, kể cả có trả hàng sau đó.'),
          cashPanels(f.hasError?null:f.data),
          productsPanel(report,catalogAvailable:p.hasData&&!p.hasError&&known(p.data!)),
          capitalPanel(f.hasError?null:f.data),
          goals(documents),
          hint('Lợi nhuận tạm tính = doanh thu − giá vốn − chi phí + điều chỉnh giá vốn trả NCC. Chi phí tháng được phân bổ theo số ngày, tổng cả tháng giữ nguyên.')
        ]))));
      });
    });
  }));
}
