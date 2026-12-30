import 'money_input.dart';
import 'field_caption.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'cloud_sync.dart';
import 'customer_search.dart';
import 'debt_statement.dart';
import 'order_amount.dart';
import 'sales_export.dart';
import 'store.dart';
import 'v2_api.dart';
import 'status_style.dart';
import 'work_priority.dart';

typedef _Snapshot=QuerySnapshot<Map<String,dynamic>>;
String _money(dynamic value)=>'${NumberFormat.decimalPattern('vi_VN').format(debtAmount(value))} đ';
DateTime? _date(dynamic value)=>value is Timestamp?value.toDate().toLocal():null;
String _time(DateTime? d)=>d==null?'Chưa rõ ngày':DateFormat('dd/MM/yyyy HH:mm').format(d);
bool _cached(SnapshotMetadata m)=>m.isFromCache||m.hasPendingWrites;
Widget _line(String label,int amount,{bool bold=false})=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
  Expanded(child:Text(label)),Text(_money(amount),style:TextStyle(fontWeight:bold?FontWeight.w800:FontWeight.w500))
]));
Widget _warning(String message)=>Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(message,style:const TextStyle(color:Colors.deepOrange,fontSize:12)));

class BalanceScreen extends StatefulWidget {
  const BalanceScreen({super.key,this.embedded=false});
  final bool embedded;
  @override State<BalanceScreen> createState()=>_BalanceScreenState();
}
class _BalanceScreenState extends State<BalanceScreen>{
  int tab=0; bool onlyDue=true; String query='';
  int minAge=0; DebtSort sort=DebtSort.amount;
  Stream<_Snapshot>? customers,suppliers,balances,saleDocs,purchaseDocs;
  @override void initState(){super.initState();if(CloudSync.instance.householdId!=null){
    customers=FamilyApi.collection('customers').snapshots(includeMetadataChanges:true);
    suppliers=FamilyApi.collection('suppliers').snapshots(includeMetadataChanges:true);
    balances=FamilyApi.collection('balances').snapshots(includeMetadataChanges:true);
    saleDocs=FamilyApi.collection('documents').where('kind',isEqualTo:'sale').snapshots(includeMetadataChanges:true);
    purchaseDocs=FamilyApi.collection('documents').where('kind',isEqualTo:'purchase').snapshots(includeMetadataChanges:true);
  }}
  @override Widget build(BuildContext context){
    if(balances==null){
      const content=Center(child:Text('Đăng nhập tài khoản gia đình để xem công nợ.'));
      return widget.embedded?content:Scaffold(appBar:AppBar(title:const Text('Công nợ')),body:content);
    }
    final customer=tab==0, prefix=customer?'customer_':'supplier_';
    void history()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ReceiptHistoryScreen()));
    final content=Column(children:[
      if(widget.embedded)Padding(padding:const EdgeInsets.fromLTRB(12,4,4,0),child:Row(children:[
        Expanded(child:Text('Công nợ & thanh toán',style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w800))),
        IconButton(tooltip:'Lịch sử thu/trả',icon:const Icon(Icons.receipt_long_outlined),onPressed:history),
      ])),
      Padding(padding:const EdgeInsets.all(12),child:SegmentedButton<int>(segments:const [
        ButtonSegment(value:0,icon:Icon(Icons.call_received,size:18),label:Text('Phải thu khách')),ButtonSegment(value:1,icon:Icon(Icons.call_made,size:18),label:Text('Phải trả NCC'))
      ],selected:{tab},onSelectionChanged:(s)=>setState((){tab=s.first;minAge=0;}))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Tìm tên hoặc số điện thoại'),onChanged:(v)=>setState(()=>query=v))),
      if(MediaQuery.viewInsetsOf(context).bottom==0) Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Wrap(spacing:6,runSpacing:2,children:[
        ChoiceChip(label:const Text('Còn nợ'),selected:onlyDue&&minAge==0,onSelected:(_)=>setState((){onlyDue=true;minAge=0;})),
        ChoiceChip(label:const Text('Tất cả'),selected:!onlyDue&&minAge==0,onSelected:(_)=>setState((){onlyDue=false;minAge=0;})),
        ChoiceChip(avatar:const Icon(Icons.history,size:16),label:const Text('Từ 7 ngày'),selected:minAge==7,onSelected:(_)=>setState((){onlyDue=true;minAge=7;sort=DebtSort.oldest;})),
        ChoiceChip(label:const Text('Từ 30 ngày'),selected:minAge==30,onSelected:(_)=>setState((){onlyDue=true;minAge=30;sort=DebtSort.oldest;})),
      ])),
      if(MediaQuery.viewInsetsOf(context).bottom==0) Padding(padding:const EdgeInsets.fromLTRB(12,4,12,8),child:FieldCaption(label: 'Sắp xếp', child: DropdownButtonFormField<DebtSort>(
        value:sort,isExpanded:true,decoration:const InputDecoration(prefixIcon:Icon(Icons.sort)),
        items:const [DropdownMenuItem(value:DebtSort.amount,child:Text('Số nợ cao nhất')),DropdownMenuItem(value:DebtSort.oldest,child:Text('Nợ lâu nhất')),DropdownMenuItem(value:DebtSort.name,child:Text('Tên A–Z'))],
        onChanged:(v){if(v!=null)setState(()=>sort=v);},
      ))),
      Expanded(child:StreamBuilder<_Snapshot>(key:ValueKey(tab),stream:customer?customers:suppliers,builder:(context,p){
        if(p.hasError)return Center(child:Text('Không tải được đối tác: ${p.error}'));
        if(!p.hasData)return const Center(child:CircularProgressIndicator());
        return StreamBuilder<_Snapshot>(stream:balances,builder:(context,b){
          if(b.hasError)return Center(child:Text('Không tải được công nợ: ${b.error}'));
          if(!b.hasData)return const Center(child:CircularProgressIndicator());
          final amounts=<String,int>{for(final d in b.data!.docs)if(d.id.startsWith(prefix))d.id.substring(prefix.length):debtAmount(d.data()['balanceVnd'])};
          final parties=<String,Map<String,dynamic>>{for(final d in p.data!.docs)d.id:d.data()};
          for(final id in amounts.keys){parties.putIfAbsent(id,()=>{'name':'Đối tác $id'});}
          return StreamBuilder<_Snapshot>(key:ValueKey(customer),stream:customer?saleDocs:purchaseDocs,builder:(context,d){
            final source=d.data;
            final ages=source==null||d.hasError?<String,DebtAge>{}:debtAges(source.docs.map((doc)=>doc.data()),customer,_date);
            final dateCache=source==null||d.hasError||_cached(source.metadata);
            final now=DateTime.now();
            final rows=parties.entries.where((e){
              final n=amounts[e.key]??0;
              final age=ages[e.key]?.days(now);
              return (!onlyDue||n>0)&&(minAge==0||(age!=null&&age>=minAge))&&CustomerSearch.matches('${e.value['name']??''}','${e.value['phone']??''}',query);
            }).toList()..sort((a,b){
              final na=CustomerSearch.fold('${a.value['name']??a.key}'), nb=CustomerSearch.fold('${b.value['name']??b.key}');
              final cmp=compareDebts(na,nb,amounts[a.key]??0,amounts[b.key]??0,ages[a.key],ages[b.key],sort);
              return cmp==0?a.key.compareTo(b.key):cmp;
            });
            final cached=_cached(p.data!.metadata)||_cached(b.data!.metadata);
            final known=!b.data!.metadata.isFromCache||b.data!.docs.isNotEmpty;
            return ListView(padding:const EdgeInsets.fromLTRB(12,4,12,24),children:[
              Card(color:customer?const Color(0xffe2f3ea):const Color(0xffffefd4),child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(customer?'Tổng phải thu khách hàng':'Tổng phải trả nhà cung cấp'),
                Text(known?_money(amounts.values.fold<int>(0,(a,v)=>a+v)):'Chưa xác minh',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
                Text(known?'${amounts.values.where((v)=>v>0).length} đối tác còn nợ':'Chưa có số liệu máy chủ'),
                if(cached)_warning('Số liệu lưu trên thiết bị, chưa xác minh số mới nhất.'),
                if(dateCache)_warning('Tuổi nợ có thể chưa đầy đủ; đang tải hoặc dùng dữ liệu đệm.'),
                const Text('Tuổi nợ tính từ phiếu còn nợ cũ nhất, không phải hạn thanh toán.',style:TextStyle(fontSize:12)),
              ]))),
              if(rows.isEmpty)Padding(padding:const EdgeInsets.all(20),child:Center(child:Text(minAge>0&&dateCache?'Chưa đủ dữ liệu để xác định tuổi nợ.':'Không có đối tác phù hợp.'))),
              for(final e in rows) Builder(builder:(context){
                final age=ages[e.key], days=age?.days(now), value=amounts[e.key];
                final unknown=value==null&&cached;
                final n=value??0;
                return Card(child:ListTile(
                  leading:CircleAvatar(backgroundColor:StatusPill.colors(unknown?StatusTone.neutral:n>0?StatusTone.attention:StatusTone.success).$1,child:Icon(customer?Icons.person_outline:Icons.storefront_outlined)),
                  title:Text('${e.value['name']??e.key}',style:const TextStyle(fontWeight:FontWeight.w700)),
                  subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    if('${e.value['phone']??''}'.trim().isNotEmpty)Text('${e.value['phone']}'),
                    Text(unknown?'Chưa xác minh':_money(n),style:TextStyle(fontSize:17,fontWeight:FontWeight.w800,color:StatusPill.colors(unknown?StatusTone.neutral:n>0?StatusTone.attention:StatusTone.success).$2)),
                    if(n>0)Padding(padding:const EdgeInsets.only(top:5),child:StatusPill(days==null?'Chưa rõ tuổi nợ':'${age!.openCount} phiếu · từ $days ngày${dateCache||(age?.undated??0)>0?' • chưa đủ dữ liệu':''}',days!=null&&days>=30?StatusTone.attention:StatusTone.info,Icons.history)),
                    if(!unknown&&n==0)const StatusPill('Đã cân',StatusTone.success,Icons.check_circle_outline),
                  ]),
                  trailing:const Icon(Icons.chevron_right),
                  onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PartyDebtScreen(partyId:e.key,partyName:'${e.value['name']??e.key}',phone:'${e.value['phone']??''}',customer:customer))),
                ));
              }),
            ]);
          });
        });
      })),
    ]);
    return widget.embedded?content:Scaffold(appBar:AppBar(title:const Text('Công nợ & thanh toán'),actions:[
      IconButton(tooltip:'Lịch sử thu/trả',icon:const Icon(Icons.receipt_long_outlined),onPressed:history)
    ]),body:content);
  }
}

class PartyDebtScreen extends StatefulWidget{
  const PartyDebtScreen({super.key,required this.partyId,required this.partyName,required this.customer,this.phone=''});
  final String partyId,partyName,phone;
  final bool customer;
  @override State<PartyDebtScreen> createState()=>_PartyDebtScreenState();
}
class _PartyDebtScreenState extends State<PartyDebtScreen>{
  late final Stream<DocumentSnapshot<Map<String,dynamic>>> balance;
  late final Stream<_Snapshot> documents;
  DateTimeRange? period;
  @override void initState(){
    super.initState();
    balance=FamilyApi.collection('balances').doc('${widget.customer?'customer':'supplier'}_${widget.partyId}').snapshots(includeMetadataChanges:true);
    documents=FamilyApi.collection('documents').where('counterpartyId',isEqualTo:widget.partyId).snapshots(includeMetadataChanges:true);
  }
  String get periodLabel=>period==null?'Tất cả': '${DateFormat('dd/MM/yyyy').format(period!.start)} – ${DateFormat('dd/MM/yyyy').format(period!.end)}';
  void _quick(int days){final n=DateTime.now(), today=DateTime(n.year,n.month,n.day);setState(()=>period=DateTimeRange(start:today.subtract(Duration(days:days-1)),end:today));}
  Future<void> _pick()async{
    final n=DateTime.now();
    final picked=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime(n.year,n.month,n.day),initialDateRange:period);
    if(picked!=null&&mounted)setState(()=>period=picked);
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.customer?'Sổ công nợ khách':'Sổ công nợ NCC')),body:
    StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:balance,builder:(context,b){
      if(b.hasError)return Center(child:Text('Không tải được công nợ: ${b.error}'));
      if(!b.hasData)return const Center(child:CircularProgressIndicator());
      final current=debtAmount(b.data!.data()?['balanceVnd']);
      return StreamBuilder<_Snapshot>(stream:documents,builder:(context,d){
        if(d.hasError)return Center(child:Text('Không tải được giao dịch: ${d.error}'));
        if(!d.hasData)return const Center(child:CircularProgressIndicator());
        final events=d.data!.docs.map((x)=>DebtEvent.from(x.id,x.data(),widget.customer,_date(x.data()['createdAt']))).whereType<DebtEvent>().toList();
        final statement=DebtStatement(events,from:period?.start,through:period?.end);
        final cached=_cached(b.data!.metadata)||_cached(d.data!.metadata);
        final invoices=events.where((e)=>['sale','purchase'].contains(e.kind)&&debtAmount(e.data['dueVnd'])>0).toList()..sort((a,b)=>(a.date??DateTime(9999)).compareTo(b.date??DateTime(9999)));
        final mismatch=statement.ledgerTotal!=current||invoices.fold<int>(0,(a,e)=>a+debtAmount(e.data['dueVnd']))!=current;
        return ListView(padding:const EdgeInsets.all(12),children:[
          Card(color:Theme.of(context).colorScheme.primaryContainer,child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(widget.partyName,style:Theme.of(context).textTheme.titleLarge),
            if(widget.phone.isNotEmpty)Text(widget.phone),
            const SizedBox(height:8),Text(widget.customer?'Khách còn nợ':'Còn phải trả'),
            Text(cached&&!b.data!.exists?'Chưa xác minh':_money(current),style:Theme.of(context).textTheme.headlineMedium),
            Text('${invoices.length} phiếu còn nợ'),
            if(cached)_warning('Dữ liệu đệm; khoản thu/trả sẽ được kiểm tra lại khi đồng bộ.'),
            if(!cached&&!mismatch)const Text('Đã khớp tổng nợ với sổ và các phiếu còn nợ.',style:TextStyle(color:Colors.green)),
            if(mismatch)_warning('Sổ giao dịch chưa khớp công nợ hiện tại. Kiểm tra đồng bộ trước khi thanh toán.'),
            FilledButton.icon(icon:const Icon(Icons.payments_outlined),label:Text(widget.customer?'Thu tiền khách':'Trả tiền NCC'),onPressed:current<=0||mismatch?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>SettlementScreen(partyId:widget.partyId,partyName:widget.partyName,kind:widget.customer?'collect':'paySupplier',amountDue:current)))),
          ]))),
          const SizedBox(height:8),
          Text('Đối soát theo ngày ghi sổ',style:Theme.of(context).textTheme.titleMedium),
          const Text('Phiếu nhập đã ghi, đơn bán đã giao và thu/trả đã đồng bộ. Số liệu kỳ cũ phản ánh các chỉnh sửa đã lưu.',style:TextStyle(fontSize:12)),
          Wrap(spacing:6,runSpacing:4,children:[
            ChoiceChip(label:const Text('Tất cả'),selected:period==null,onSelected:(_)=>setState(()=>period=null)),
            ActionChip(label:const Text('7 ngày'),onPressed:()=>_quick(7)),
            ActionChip(label:const Text('30 ngày'),onPressed:()=>_quick(30)),
            for(final k in ['Tuần này','Tháng này','Năm nay']) ActionChip(label:Text(k),onPressed:(){final n=DateTime.now(),t=DateTime(n.year,n.month,n.day);setState(()=>period=DateTimeRange(start:k=='Tuần này'?DateTime(t.year,t.month,t.day-t.weekday+1):k=='Tháng này'?DateTime(t.year,t.month):DateTime(t.year),end:t));}),
            ActionChip(label:const Text('Chọn kỳ'),avatar:const Icon(Icons.date_range,size:18),onPressed:_pick),
          ]),
          Text(periodLabel),
          Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(children:[
            _line('Nợ đầu kỳ',statement.opening),_line(widget.customer?'Tiền bán trong kỳ':'Tiền nhập + phí trong kỳ',statement.increase),
            _line('Đã thanh toán trong kỳ',statement.paid),_line('Giảm nợ do trả hàng',statement.returnReduction),
            _line('Tiền hoàn lại',statement.paid-statement.cash),
            const Divider(),_line('Nợ cuối kỳ theo sổ',statement.closing,bold:true),
            if(statement.undated>0)_warning('${statement.undated} giao dịch thiếu ngày; báo cáo theo kỳ có thể chưa đầy đủ.'),
            OutlinedButton.icon(icon:const Icon(Icons.download_outlined),label:const Text('Xuất bảng đối soát CSV'),onPressed:()async{
              try{await exportSalesCsv('cong_no_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv',debtStatementCsv(widget.partyName,widget.phone,statement,current,periodLabel,cached,_time,actorLabel:CloudSync.instance.personName));}
              catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Không xuất được: $e')));}
            }),
          ]))),
          const SizedBox(height:10),Text('Giao dịch trong kỳ',style:Theme.of(context).textTheme.titleMedium),
          if(statement.events.isEmpty)const Padding(padding:EdgeInsets.all(16),child:Text('Không có giao dịch trong kỳ.')),
          for(final e in statement.events.reversed)Card(child:ListTile(
            title:Text(e.label),subtitle:Text('${_time(e.date)}\n${e.reference}${e.data['paymentMethod']==null?'':' · ${e.data['paymentMethod']}'}'),
            trailing:Text('${e.delta>0?'+':''}${_money(e.delta)}',style:const TextStyle(fontWeight:FontWeight.w600)),
            onTap:()=>_showEvent(context,e),
          )),
          const SizedBox(height:12),Text('Các phiếu còn nợ (mọi kỳ)',style:Theme.of(context).textTheme.titleMedium),
          for(final e in invoices)ListTile(title:Text('${e.label} · ${_time(e.date)}'),subtitle:Text(e.reference),trailing:Text(_money(e.data['dueVnd'])),onTap:()=>_showEvent(context,e)),
        ]);
      });
    }));
}

Future<void> _showEvent(BuildContext context,DebtEvent e)=>showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
  title:Text(e.label),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Mã: ${e.reference}'),Text(_time(e.date)),
    if(e.data['createdBy']!=null)Text('Người ghi: ${CloudSync.instance.personName(e.data['createdBy'])}'),
    if(e.increase!=0)_line('Tiền hàng',e.increase),if(e.reduction!=0)_line('Giảm công nợ',e.reduction),
    if(e.data['dueVnd']!=null)_line('Còn nợ phiếu hiện tại',debtAmount(e.data['dueVnd'])),
    if(e.data['previousBalanceVnd']!=null)_line('Nợ trước khi ghi phiếu',debtAmount(e.data['previousBalanceVnd'])),
    if(e.data['remainingBalanceVnd']!=null)_line('Nợ sau khi ghi phiếu',debtAmount(e.data['remainingBalanceVnd'])),
    if(e.data['paymentMethod']!=null)Text('Hình thức: ${e.data['paymentMethod']}'),
    if('${e.data['note']??e.data['reason']??''}'.isNotEmpty)Text('Ghi chú: ${e.data['note']??e.data['reason']}'),
    for(final l in (e.data['lines'] as List? ?? const []).whereType<Map>())Text('${l['productName']??l['productId']??'Mặt hàng'} · ${debtAmount(l['quantityMilli'])/1000} ${l['unit']??''}'),
    if(e.data['allocations'] is List)const Text('Tự phân bổ vào phiếu cũ:',style:TextStyle(fontWeight:FontWeight.bold)),
    for(final a in (e.data['allocations'] as List? ?? const []).whereType<Map>())Text('${a['id']}: ${_money(a['amountVnd'])}'),
  ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng'))],
));

class ReceiptHistoryScreen extends StatefulWidget {
  const ReceiptHistoryScreen({super.key});
  @override State<ReceiptHistoryScreen> createState()=>_ReceiptHistoryScreenState();
}
class _ReceiptHistoryScreenState extends State<ReceiptHistoryScreen>{
  int tab=0;String query='';
  late final Stream<_Snapshot> source;
  @override void initState(){super.initState();source=FamilyApi.collection('documents').snapshots(includeMetadataChanges:true);}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Lịch sử thu/trả')),body:Column(children:[
    Padding(padding:const EdgeInsets.all(12),child:SegmentedButton<int>(segments:const [ButtonSegment(value:0,label:Text('Thu khách')),ButtonSegment(value:1,label:Text('Trả NCC'))],selected:{tab},onSelectionChanged:(v)=>setState(()=>tab=v.first))),
    Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:TextField(onChanged:(v)=>setState(()=>query=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Tìm đối tác hoặc mã phiếu'))),
    Expanded(child:StreamBuilder<_Snapshot>(stream:source,builder:(context,s){
      if(s.hasError)return Center(child:Text('${s.error}'));
      if(!s.hasData)return const Center(child:CircularProgressIndicator());
      final rows=s.data!.docs.where((d)=>d.data()['kind']==(tab==0?'collect':'paySupplier')&&d.data()['status']=='posted'&&CustomerSearch.fold('${d.data()['counterpartyName']} ${d.data()['receiptNo']}').contains(CustomerSearch.fold(query))).toList()
        ..sort((a,b)=>(_date(b.data()['createdAt'])??DateTime(0)).compareTo(_date(a.data()['createdAt'])??DateTime(0)));
      return ListView(padding:const EdgeInsets.all(12),children:[
        if(_cached(s.data!.metadata))_warning('Dữ liệu lưu trên thiết bị.'),
        if(rows.isEmpty)const Center(child:Text('Không có phiếu thu/trả phù hợp.')),
        for(final d in rows)Card(child:ListTile(title:Text('${d.data()['counterpartyName']??d.data()['counterpartyId']}'),subtitle:Text('${d.data()['receiptNo']??d.id} · ${_time(_date(d.data()['createdAt']))}'),trailing:Text(_money(d.data()['paidVnd'])),onTap:()=>_showEvent(context,DebtEvent.from(d.id,d.data(),tab==0,_date(d.data()['createdAt']))!))),
      ]);
    }))
  ]));
}

class SettlementScreen extends StatefulWidget{
  const SettlementScreen({super.key,required this.partyId,required this.partyName,required this.kind,required this.amountDue});
  final String partyId,partyName,kind;
  final int amountDue;
  @override State<SettlementScreen> createState()=>_SettlementScreenState();
}
class _SettlementScreenState extends State<SettlementScreen>{
  final amount=MoneyController(),note=TextEditingController();
  final id=const Uuid().v4();
  late final String? owner,household;
  late final Stream<DocumentSnapshot<Map<String,dynamic>>> balance;
  String method='Chuyển khoản';bool busy=false;
  @override void initState(){
    super.initState();owner=CloudSync.instance.currentUser?.uid;household=CloudSync.instance.householdId;
    balance=FamilyApi.collection('balances').doc('${widget.kind=='collect'?'customer':'supplier'}_${widget.partyId}').snapshots(includeMetadataChanges:true);
  }
  @override void dispose(){amount.dispose();note.dispose();super.dispose();}
  bool get sameSession=>owner==CloudSync.instance.currentUser?.uid&&household==CloudSync.instance.householdId;
  int? get requested{try{return parseOrderAmount(amount.text,'Số tiền');}catch(_){return null;}}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> submit(int due)async{
    if(busy)return;
    final n=requested;
    if(!sameSession||owner==null||household==null){message('Phiên đăng nhập đã thay đổi. Mở lại công nợ.');return;}
    if(n==null||n<=0||n>due){message('Số tiền phải lớn hơn 0 và không vượt công nợ.');return;}
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(widget.kind=='collect'?'Xác nhận đã thu tiền?':'Xác nhận đã trả tiền?'),
      content:Text('${widget.partyName}\nSố tiền: ${_money(n)}\nDự kiến còn nợ: ${_money(due-n)}\nChỉ xác nhận khi tiền thực sự đã được thanh toán.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Quay lại')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Xác nhận'))]));
    if(ok!=true||!mounted||busy||!sameSession)return;
    setState(()=>busy=true);
    try{
      final pending=await Store.instance.pendingOperations(uid:owner,householdId:household);
      if(!sameSession)throw StateError('Phiên đăng nhập đã thay đổi.');
      if(pending.any((p)=>p.type=='settlement'&&p.payload['counterpartyId']==widget.partyId&&p.payload['kind']==widget.kind&&p.id!=id)){
        message('Đối tác này có phiếu thu/trả chưa đồng bộ trên máy. Kiểm tra hàng đợi trước khi ghi thêm.');return;
      }
      final synced=await CloudSync.instance.queueAndSync('settlement',{
        'idempotencyKey':id,
        'receiptNo':'${widget.kind=='collect'?'PT':'PC'}-${id.substring(0,8).toUpperCase()}',
        'kind':widget.kind,'counterpartyId':widget.partyId,'amountVnd':n,'paymentMethod':method,'note':note.text.trim()
      },id:id);
      message(synced?'Đã ghi phiếu và cập nhật công nợ.':'Đã lưu phiếu chờ đồng bộ; chưa trừ công nợ máy chủ. Không lập lại phiếu.');
      if(mounted)Navigator.pop(context);
    }catch(e){
      try{
        if(await Store.instance.hasPendingOperation(id)){
          message('Phiếu đã nằm trong hàng đợi. Không lập lại phiếu.');if(mounted)Navigator.pop(context);return;
        }
        if(sameSession){
          final found=await FamilyApi.operationStatus(id);
          if(found['kind']==widget.kind&&found['counterpartyId']==widget.partyId){
            message('Máy chủ đã ghi phiếu.');if(mounted)Navigator.pop(context);return;
          }
        }
      }catch(_){}
      message('Chưa xác minh kết quả phiếu $id: $e. Kiểm tra lịch sử và hàng đợi trước khi thử lại.');
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    final collect=widget.kind=='collect', n=requested;
    return Scaffold(appBar:AppBar(title:Text(collect?'Thu tiền khách':'Trả tiền NCC')),body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:balance,builder:(context,s){
      final known=s.hasData&&(!s.data!.metadata.isFromCache||s.data!.exists);
      final due=known?debtAmount(s.data!.data()?['balanceVnd']):widget.amountDue;
      final valid=n!=null&&n>0&&n<=due;
      return SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
        Card(color:Theme.of(context).colorScheme.primaryContainer,child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(widget.partyName,style:Theme.of(context).textTheme.titleLarge),_line('Công nợ hiện tại',due,bold:true),
          if(!known||_cached(s.data!.metadata))_warning('Chưa xác minh số mới nhất; phiếu chờ sẽ được kiểm tra khi đồng bộ.'),
        ]))),
        const SizedBox(height:12),
        FieldCaption(label: collect?'Số tiền khách trả':'Số tiền thanh toán NCC', child: TextField(controller:amount,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],enabled:!busy,onChanged:(_)=>setState((){}),decoration:InputDecoration(suffixText:'đ',errorText:amount.text.isNotEmpty&&!valid?'Số tiền không hợp lệ hoặc vượt nợ':null))),
        Align(alignment:Alignment.centerRight,child:TextButton(onPressed:busy||due<=0?null:()=>setState(()=>amount.setAmount(due)),child:const Text('Thanh toán hết nợ'))),
        if(valid)_line('Còn nợ dự kiến',due-n!,bold:true),
        FieldCaption(label: 'Hình thức', child: DropdownButtonFormField<String>(value:method,decoration:const InputDecoration(),items:const [
          DropdownMenuItem(value:'Chuyển khoản',child:Text('Chuyển khoản')),DropdownMenuItem(value:'Tiền mặt',child:Text('Tiền mặt')),DropdownMenuItem(value:'Khác',child:Text('Khác')),
        ],onChanged:busy?null:(v){if(v!=null)setState(()=>method=v);})),
        const SizedBox(height:8),
        Text('Quỹ ${CloudSync.instance.personName(owner)} · ${collect?'Người thu':'Người chi'}: ${CloudSync.instance.personName(owner)}'),
        const SizedBox(height:12),
        FieldCaption(label: 'Ghi chú (không bắt buộc)', child: TextField(controller:note,enabled:!busy,maxLength:300,decoration:const InputDecoration(hintText:'Ví dụ: thanh toán tiền hàng tuần này'))),
        const Text('Không cần chọn đơn. Tiền được tự trừ vào các phiếu còn nợ cũ nhất; chỉ giảm công nợ, không ghi lại doanh thu/chi phí.'),
        const SizedBox(height:16),
        FilledButton.icon(onPressed:busy||!valid||!sameSession?null:()=>submit(due),icon:const Icon(Icons.check),label:Text(busy?'Đang ghi…':collect?'Ghi phiếu thu':'Ghi phiếu trả')),
      ]));
    }));
  }
}
