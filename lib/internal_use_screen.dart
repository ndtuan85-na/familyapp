import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'cloud_sync.dart';
import 'customer_search.dart';
import 'field_caption.dart';
import 'internal_use.dart';
import 'order_amount.dart';
import 'stock_alerts.dart';
import 'v2_api.dart';
import 'ledger_screen.dart';

class InternalUseScreen extends StatefulWidget {
  const InternalUseScreen({super.key});
  @override State<InternalUseScreen> createState()=>_InternalUseScreenState();
}
class _InternalUseScreenState extends State<InternalUseScreen>{
  late final String h,a;
  @override void initState(){super.initState();h=FamilyApi.household;a=FamilyApi.uid;_restore();}
  late final products=FamilyApi.collection('products').snapshots(includeMetadataChanges:true);
  late final stocks=FamilyApi.collection('stock').snapshots(includeMetadataChanges:true);
  final quantity=TextEditingController(),note=TextEditingController();
  String id=const Uuid().v4();
  bool restoring=true,restoreFailed=false;
  String get pendingKey=>'familyapp.internalUse.$h.$a';
  Future<void> _restore()async{
    try{
      final prefs=await SharedPreferences.getInstance();
      final raw=prefs.getString(pendingKey);
      if(!mounted)return;
      if(raw!=null){
        final m=jsonDecode(raw) as Map<String,dynamic>;
        setState((){id=m['id'] as String;selected=m['productId'] as String;unit=m['unit'] as String;name=m['name'] as String;requested=m['quantity'] as int;reason=m['reason'] as String;note.text=m['note'] as String;quantity.text=qty(requested!);uncertain=true;error='Có phiếu chưa xác minh. Bấm Kiểm tra / thử lại; không ghi phiếu mới.';});
      }
    }catch(e){if(mounted)setState((){restoreFailed=true;error='Không đọc được phiếu chờ trên thiết bị. Hãy mở lại chức năng để kiểm tra.';});}
    finally{if(mounted)setState(()=>restoring=false);}
  }
  String? selected,unit,name,error;
  String reason=internalUseReasons.first;
  bool busy=false,uncertain=false;
  int? requested;
  bool get same=>CloudSync.instance.householdId==h&&CloudSync.instance.currentUser?.uid==a;
  String qty(int v)=>NumberFormat('0.###','vi_VN').format(v/1000);
  String money(int v)=>'${NumberFormat.decimalPattern('vi_VN').format(v)} đ';
  @override void dispose(){quantity.dispose();note.dispose();super.dispose();}
  Future<void> save()async{
    if(busy||restoring||restoreFailed||!same||selected==null||unit==null)return;
    int q;
    try{q=uncertain?requested!:parseOrderQuantity(quantity.text,'Số lượng');}
    catch(e){setState(()=>error='$e');return;}
    if(!uncertain){
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Xác nhận xuất kho'),
        content:Text('$name · ${qty(q)} $unit\n$reason\nHàng sẽ giảm khỏi kho, không ghi doanh thu hay công nợ.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Quay lại')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Xác nhận'))]));
      if(ok!=true||!mounted||!same)return;
    }
    setState((){busy=true;error=null;requested=q;});
    try{
      final prefs=await SharedPreferences.getInstance();
      // Persist the exact request before any server write; recovery survives reload.
      final payload=jsonEncode({'id':id,'productId':selected,'unit':unit,'name':name,'quantity':q,'reason':reason,'note':note.text});
      if(!await prefs.setString(pendingKey,payload))throw StateError('Không lưu được yêu cầu trên thiết bị. Chưa ghi kho.');
      if(!same)throw StateError('Phiên đăng nhập đã thay đổi.');
      final result=await FamilyApi.recordInternalUse(householdId:h,actor:a,id:id,productId:selected!,unit:unit!,quantityMilli:q,reason:reason,note:note.text);
      await prefs.remove(pendingKey);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Đã xuất kho · Giá vốn ${money((result['inventoryValueRemovedVnd'] as num).toInt())}')));
      Navigator.pop(context,true);
    }catch(e){
      // Business validation is returned from the transaction before any write.
      // For a transport error leave the durable request intact.
      var cleared=false;
      if(e is InternalUseRejected){
        try{final prefs=await SharedPreferences.getInstance();cleared=await prefs.remove(pendingKey);}catch(_){}
      }
      if(mounted)setState((){
        busy=false;
        // A lost response may be a successful write. Retry the same payload/ID.
        uncertain=!cleared;
        if(cleared)id=const Uuid().v4();
        error=uncertain?'Chưa xác minh phiếu $id. Bấm Kiểm tra / thử lại để dùng đúng mã phiếu, không lập phiếu mới.':'${e.toString().replaceFirst('Bad state: ','')}';
      });
    }
  }
  Future<void> pick(Map<String,Map<String,dynamic>> catalog,Map<String,Map<String,dynamic>> stock)async{
    final rows=catalog.entries.where((e)=>(StockQuantity.from(stock[e.key]).available??0)>0).map((e)=>{'id':e.key,'name':'${e.value['name']??e.key}','phone':''}).toList();
    // A dedicated simple search rather than the supplier creation picker.
    final result=await showDialog<String>(context:context,builder:(ctx){
      var query='';
      return StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(title:const Text('Chọn hải sản còn tồn kê'),
        content:SizedBox(width:420,height:320,child:Column(children:[
          TextField(onChanged:(v)=>refresh(()=>query=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Tìm tên hải sản')),
          Expanded(child:ListView(children:[for(final r in CustomerSearch.ordered(rows,query,name:(r)=>r['name']!))
            ListTile(title:Text(r['name']!),subtitle:Text('Có thể xuất: ${qty(StockQuantity.from(stock[r['id']]).available!)} ${catalog[r['id']]?['baseUnit']??''}'),onTap:()=>Navigator.pop(ctx,r['id']))])),
          if(rows.isEmpty)const Text('Không có mặt hàng còn tồn kê.'),
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng'))]));
    });
    if(result!=null&&mounted&&same)setState((){selected=result;name='${catalog[result]?['name']??result}';unit='${catalog[result]?['baseUnit']??''}';error=null;});
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(title:const Text('Xuất dùng / biếu tặng')),
    body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:products,builder:(context,p)=>
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stocks,builder:(context,s){
        if(restoring)return const Center(child:CircularProgressIndicator());
        if(!same)return const Center(child:Text('Phiên đăng nhập thay đổi. Mở lại chức năng.'));
        final catalog={for(final d in p.data?.docs??<QueryDocumentSnapshot<Map<String,dynamic>>>[])d.id:d.data()};
        final stock={for(final d in s.data?.docs??<QueryDocumentSnapshot<Map<String,dynamic>>>[])d.id:d.data()};
        final fresh=p.hasData&&s.hasData&&!p.hasError&&!s.hasError&&!p.data!.metadata.isFromCache&&!s.data!.metadata.isFromCache&&!p.data!.metadata.hasPendingWrites&&!s.data!.metadata.hasPendingWrites;
        final available=StockQuantity.from(stock[selected]).available;
        final locked=busy||uncertain||restoreFailed;
        int? estimated;
        final stockRow=stock[selected];
        if(stockRow!=null&&available!=null&&fresh){
          try{
            estimated=internalUseCost((stockRow['valueVnd'] as num).toInt(),(stockRow['qtyMilli'] as num).toInt(),parseOrderQuantity(quantity.text,'Số lượng'),available);
          }catch(_){}
        }
        return ListView(padding:const EdgeInsets.all(16),children:[
          const Text('Dành cho hàng gia đình ăn hoặc biếu người nhà. Xuất theo giá vốn, không tạo đơn bán, không ghi thu/chi tiền.'),
          const SizedBox(height:12),
          if(!fresh)const Text('Cần mạng để xác nhận tồn kho mới nhất.',style:TextStyle(color:Colors.orange)),
          OutlinedButton.icon(onPressed:locked||!fresh?null:()=>pick(catalog,stock),icon:const Icon(Icons.set_meal_outlined),label:Text(name??'Tìm và chọn hải sản')),
          if(selected!=null)Text('Tồn có thể sử dụng: ${available==null?'Chưa rõ':qty(available)} ${unit??''}'),
          const SizedBox(height:12),
          FieldCaption(label:'Số lượng (${unit??'đơn vị chuẩn'})',child:TextField(controller:quantity,enabled:!locked,onChanged:(_)=>setState((){}),keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration())),
          if(estimated!=null)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Giá vốn dự kiến: ${money(estimated)}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            const Text('Tự tính theo giá vốn bình quân. Chi phí hàng sử dụng được theo dõi riêng.'),
          ]))),
          const SizedBox(height:12),
          FieldCaption(label:'Mục đích',child:DropdownButtonFormField<String>(isExpanded:true,value:reason,items:[for(final r in internalUseReasons)DropdownMenuItem(value:r,child:Text(r))],onChanged:locked?null:(v)=>setState(()=>reason=v??reason))),
          const SizedBox(height:12),
          FieldCaption(label:'Ghi chú (không bắt buộc)',child:TextField(controller:note,enabled:!locked,maxLength:300,decoration:const InputDecoration())),
          if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
          FilledButton.icon(onPressed:busy||restoreFailed||selected==null||(!fresh&&!uncertain)?null:save,icon:const Icon(Icons.check),label:Text(busy?'Đang ghi kho…':uncertain?'Kiểm tra / thử lại':'Ghi phiếu xuất dùng')),
          if(!busy)TextButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const LedgerScreen(internalUseOnly:true))),icon:const Icon(Icons.history),label:const Text('Lịch sử xuất dùng / biếu tặng')),
        ]);
      }))));
}
