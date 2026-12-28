import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'money_input.dart';
import 'server_transaction.dart';
import 'v2_api.dart';
import 'family_names.dart';
import 'cloud_sync.dart';

class BusinessControls extends StatefulWidget {
  const BusinessControls({super.key});
  @override State<BusinessControls> createState()=>_BusinessControlsState();
}
class _BusinessControlsState extends State<BusinessControls>{
  final root=FamilyApi.db.collection('households').doc(FamilyApi.household);
  final actor=FamilyApi.uid;
  late Future<Map<String,dynamic>> initialized;
  String selectedFund='all',priceSearch='';
  String displayFund(QueryDocumentSnapshot<Map<String,dynamic>> f)=>fundName(f.id,f.data(),alias:CloudSync.instance.personAlias(f.data()['owner']));
  late DateTimeRange period=DateTimeRange(start:DateTime(DateTime.now().year,DateTime.now().month),end:DateTime.now());
  DateTime get firstDay=>DateTime(period.start.year,period.start.month,period.start.day);
  DateTime get nextDay=>DateTime(period.end.year,period.end.month,period.end.day+1);
  Query<Map<String,dynamic>> history(String name)=>root.collection(name)
    .where('at',isGreaterThanOrEqualTo:Timestamp.fromDate(firstDay))
    .where('at',isLessThan:Timestamp.fromDate(nextDay)).orderBy('at',descending:true);
  Future<void> choosePeriod()async{
    final r=await showDateRangePicker(context:context,firstDate:DateTime(2018),lastDate:DateTime.now(),initialDateRange:period);
    if(r!=null&&mounted)setState(()=>period=r);
  }
  @override void initState(){super.initState();initialized=FamilyServer.call('initCashFunds',{'householdId':root.id,'actor':actor});}
  String money(num n)=>'${NumberFormat.decimalPattern('vi_VN').format(n)} đ';
  int number(dynamic n)=>n is num?n.toInt():0;
  String when(dynamic stamp)=>stamp is Timestamp?DateFormat('dd/MM/yyyy HH:mm').format(stamp.toDate().toLocal()):'';
  String label(String k)=>const {
    'transfer':'Chuyển quỹ nội bộ','in':'Bổ sung / đầu kỳ','out':'Chi điều chỉnh',
    'saleAdvance':'Ứng trước đơn bán','saleAdvanceRefund':'Hoàn ứng trước','salePayment':'Thu khi giao hàng',
    'purchasePayment':'Trả tiền nhập hàng','purchasePaymentCorrection':'Điều chỉnh tiền nhập',
    'collect':'Thu công nợ','paySupplier':'Trả công nợ NCC','expense':'Chi phí',
    'saleReturn':'Hoàn tiền khách','purchaseReturn':'NCC hoàn tiền',
    'retailVnd':'Giá lẻ','wholesaleVnd':'Giá sỉ','wholesaleConfigured':'Cấu hình giá sỉ',
    'lastPurchaseVnd':'Giá nhập','retailThresholdMilli':'Ngưỡng lượng','retailThresholdVnd':'Giá theo ngưỡng'
  }[k]??k;
  bool valid()=>FamilyApi.uid==actor&&FamilyApi.household==root.id;
  Future<void> entry(List<QueryDocumentSnapshot<Map<String,dynamic>>> funds) async {
    final own=funds.where((f)=>f.data()['owner']==actor).toList();
    if(own.isEmpty)return;
    String from=own.first.id,to=funds.firstWhere((f)=>f.id!=from,orElse:()=>own.first).id,kind='transfer';
    final amount=TextEditingController(),note=TextEditingController();
    final prefs=await SharedPreferences.getInstance();
    final pendingKey='family_cash_pending_${root.id}_$actor';
    Map<String,dynamic>? pending;
    final raw=prefs.getString(pendingKey);
    if(raw!=null){try{pending=Map<String,dynamic>.from(jsonDecode(raw) as Map);}catch(_){/* Invalid local draft. */}}
    String key=pending?['id'] as String? ?? const Uuid().v4();
    if(pending!=null){
      kind='${pending['kind']}';from='${pending['from']}';to='${pending['to']}';
      if(!own.any((f)=>f.id==from))from=own.first.id;
      if(!funds.any((f)=>f.id==to))to=funds.first.id;
      amount.text=moneyText(pending['amount']);note.text='${pending['note']}';
    }
    bool busy=false;String? error=pending==null?null:'Có giao dịch chưa rõ kết quả. Hãy xác nhận lại cùng mã.';
    await showDialog<void>(context:context,barrierDismissible:false,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>PopScope(canPop:!busy,child:AlertDialog(title:const Text('Ghi sổ quỹ'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      DropdownButton<String>(value:kind,isExpanded:true,items:const [DropdownMenuItem(value:'transfer',child:Text('Chuyển quỹ nội bộ')),DropdownMenuItem(value:'in',child:Text('Bổ sung vốn / số dư đầu kỳ')),DropdownMenuItem(value:'out',child:Text('Rút vốn / điều chỉnh'))],onChanged:busy?null:(v)=>refresh(()=>kind=v!)),
      if(kind!='in') ...[const Text('Quỹ chuyển / chi'),DropdownButton<String>(isExpanded:true,value:from,items:[for(final f in own)DropdownMenuItem(value:f.id,child:Text(displayFund(f),overflow:TextOverflow.ellipsis))],onChanged:busy?null:(v)=>refresh(()=>from=v!))],
      if(kind!='out') ...[const Text('Quỹ nhận'),DropdownButton<String>(isExpanded:true,value:to,items:[for(final f in funds)DropdownMenuItem(value:f.id,child:Text(displayFund(f),overflow:TextOverflow.ellipsis))],onChanged:busy?null:(v)=>refresh(()=>to=v!))],
      const Text('Số tiền (đ)'),TextField(controller:amount,enabled:!busy,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()]),
      const Text('Lý do'),TextField(controller:note,enabled:!busy,maxLength:300),
      const Text('Không ghi lại khoản đã tự động liên kết chứng từ. Chuyển quỹ không làm tăng doanh thu.'),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
    ])),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(ctx),child:const Text('Hủy')),FilledButton(onPressed:busy?null:()async{
      final n=int.tryParse(amount.text.replaceAll('.',''))??0;
      if(n<=0||n>9007199254740991||note.text.trim().isEmpty||(kind=='transfer'&&from==to)){refresh(()=>error='Kiểm tra số tiền, lý do và quỹ nhận.');return;}
      refresh((){busy=true;error=null;});
      try{
        if(!valid())throw StateError('Phiên đã đổi');
        final payload={'householdId':root.id,'actor':actor,'id':key,'kind':kind,'from':from,'to':to,'amount':n,'note':note.text.trim()};
        if(pending!=null && jsonEncode(pending)!=jsonEncode(payload))throw StateError('Chưa rõ kết quả giao dịch trước. Khôi phục đúng nội dung và thử lại.');
        if(!await prefs.setString(pendingKey,jsonEncode(payload)))throw StateError('Không lưu được mã giao dịch trên máy.');
        pending=payload;
        await FamilyServer.call('cashOperation',payload);
        await prefs.remove(pendingKey);
        if(ctx.mounted)Navigator.pop(ctx);
      }catch(e){
        if((e is StateError || (e is FirebaseException && ['failed-precondition','invalid-argument','permission-denied','unauthenticated'].contains(e.code))) && !e.toString().contains('Mã giao dịch đã dùng') && !e.toString().contains('Chưa rõ kết quả')){
          await prefs.remove(pendingKey);pending=null;key=const Uuid().v4();
        }
        if(ctx.mounted)refresh((){busy=false;error='Chưa xác nhận: $e. Nếu chưa rõ kết quả, thử lại cùng nội dung.';});
      }
    },child:Text(busy?'Đang lưu…':'Lưu'))]))));
    amount.dispose();note.dispose();
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Sổ quỹ và lịch sử giá')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Mọi khoản thu, chi từ chứng từ mới tự ghi theo tài khoản thao tác. Số dư âm nghĩa là đã chi nhiều hơn tiền ghi nhận; nhập số dư đầu kỳ sau đối chiếu.'),
    OutlinedButton.icon(onPressed:choosePeriod,icon:const Icon(Icons.date_range),label:Text('${DateFormat('dd/MM/yyyy').format(period.start)} – ${DateFormat('dd/MM/yyyy').format(period.end)}')),
    FutureBuilder(future:initialized,builder:(context,s)=>s.hasError?ListTile(title:Text('Chưa kết nối được sổ quỹ. Kiểm tra mạng; nếu vẫn lỗi, quản trị viên cần cập nhật Firestore Rules bản miễn phí.'),trailing:IconButton(onPressed:()=>setState(()=>initialized=FamilyServer.call('initCashFunds',{'householdId':root.id,'actor':actor})),icon:const Icon(Icons.refresh))):s.connectionState==ConnectionState.waiting?const LinearProgressIndicator():const SizedBox.shrink()),
    StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:root.collection('cashFunds').snapshots(),builder:(context,s){
      if(s.hasError)return const Text('Chưa tải được dữ liệu. Kiểm tra mạng và quyền đồng bộ.');if(!s.hasData)return const CircularProgressIndicator();
      final funds=s.data!.docs.toList()..sort((a,b)=>displayFund(a).compareTo(displayFund(b))); final names={for(final f in funds)f.id:displayFund(f)};
      final own=funds.where((f)=>f.data()['owner']==actor);
      final actors={for(final f in funds)if(f.data()['owner']!=null)f.data()['owner']:displayFund(f).replaceFirst('Quỹ ','')};
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Card(child:ListTile(title:const Text('Tổng số dư các quỹ'),trailing:Text(money(funds.fold<int>(0,(n,f)=>n+number(f.data()['balance'])))))),
        for(final f in funds)Card(child:ListTile(title:Text(displayFund(f)),subtitle:Text(f.id.startsWith('person_')?'Quỹ tự động':'Quỹ thủ công từ bản cũ'),trailing:Text(money(number(f.data()['balance']))))),
        FilledButton(onPressed:own.isEmpty?null:()=>entry(funds),child:const Text('Chuyển quỹ / điều chỉnh số dư')),
        const Divider(),const Text('Nhật ký quỹ theo kỳ',style:TextStyle(fontWeight:FontWeight.bold)),
        DropdownButton<String>(isExpanded:true,value:names.containsKey(selectedFund)?selectedFund:'all',items:[
          const DropdownMenuItem(value:'all',child:Text('Tất cả quỹ')),
          for(final f in funds)DropdownMenuItem(value:f.id,child:Text(displayFund(f),overflow:TextOverflow.ellipsis))
        ],onChanged:(v)=>setState(()=>selectedFund=v??'all')),
        StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:history('cashJournal').snapshots(),builder:(context,j){
          if(j.hasError)return const Text('Chưa tải được nhật ký. Kiểm tra mạng và quyền đồng bộ.');if(!j.hasData)return const LinearProgressIndicator();
          final entries=j.data!.docs.where((d)=>selectedFund=='all'||d.data()['from']==selectedFund||d.data()['to']==selectedFund).toList();
          var incoming=0,outgoing=0;
          for(final d in entries){final r=d.data();if(selectedFund=='all'&&r['kind']=='transfer')continue;
            if(selectedFund=='all'?(r['to']??'')!='':r['to']==selectedFund)incoming+=number(r['amount']);
            if(selectedFund=='all'?(r['from']??'')!='':r['from']==selectedFund)outgoing+=number(r['amount']);
          }
          return Column(children:[
            Card(child:ListTile(title:const Text('Phát sinh trong kỳ'),subtitle:Text('Thu vào: ${money(incoming)}\nChi ra: ${money(outgoing)}\nSố giao dịch: ${entries.length}'))),
            if(entries.isEmpty)const Text('Không có giao dịch trong kỳ.'),
            for(final d in entries)ListTile(title:Text(label('${d.data()['kind']}')),
              subtitle:Text('${when(d.data()['at'])} · ${CloudSync.instance.personAlias(d.data()['actor'])??actors[d.data()['actor']]??CloudSync.instance.personName(d.data()['actor'])}\n${names[d.data()['from']]??''} ${d.data()['kind']=='transfer'?'→':''} ${names[d.data()['to']]??''}\n${d.data()['source']??d.data()['note']??''}'),
              trailing:Text(money(number(d.data()['amount']))))
          ]);
        }),
      ]);
    }),
    const Divider(),const Text('Lịch sử giá theo kỳ',style:TextStyle(fontWeight:FontWeight.bold)),
    TextField(decoration:const InputDecoration(hintText:'Tìm tên hoặc mã mặt hàng',prefixIcon:Icon(Icons.search)),onChanged:(v)=>setState(()=>priceSearch=v.trim().toLowerCase())),
    StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:history('priceHistory').snapshots(),builder:(context,s)=>Column(children:[
      if(s.hasError)const Text('Chưa tải được dữ liệu. Kiểm tra mạng và quyền đồng bộ.'),for(final d in (s.data?.docs??[]).where((d)=>priceSearch.isEmpty||'${d.data()['productName']} ${d.data()['productId']}'.toLowerCase().contains(priceSearch)))Builder(builder:(context){
        final r=d.data(),before=Map<String,dynamic>.from(d.data()['before'] as Map? ?? {}),after=Map<String,dynamic>.from(d.data()['after'] as Map? ?? {});
        String val(String k,dynamic v)=>v==null?'—':k=='retailThresholdMilli'&&v is num?'${v/1000}':v is num?money(v):'$v';
        return Card(child:ListTile(title:Text('${r['productName']??r['productId']}'),subtitle:Text('${when(r['at'])} · ${CloudSync.instance.personName(r['actor'])}\n${r['source']??'Bản cũ'}\n${after.keys.map((k)=>'${label(k)}: ${val(k,before[k])} → ${val(k,after[k])}').join('\n')}')));
      })])),
  ]));
}
