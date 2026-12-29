import 'money_input.dart';
import 'field_caption.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'customer_search.dart';
import 'stock_alerts.dart';
import 'cloud_sync.dart';
import 'order_amount.dart';
import 'v2_api.dart';
import 'price_table.dart';
import 'price_export.dart';

/// Live price list with optional embedding in the bottom navigation.
class PriceListScreen extends StatefulWidget {
  const PriceListScreen({super.key,this.embedded=false});
  final bool embedded;
  @override State<PriceListScreen> createState()=>_PriceListScreenState();
}
class _PriceListScreenState extends State<PriceListScreen>{
  late final String household,actor;
  @override void initState(){super.initState();household=FamilyApi.household;actor=FamilyApi.uid;}
  late final products=FamilyApi.collection('products').snapshots(includeMetadataChanges:true);
  late final stock=FamilyApi.collection('stock').snapshots(includeMetadataChanges:true);
  bool get same=>CloudSync.instance.householdId==household&&CloudSync.instance.currentUser?.uid==actor;
  bool inStock=true;String query='';
  Future<void> _edit(String id,Map<String,dynamic> data)async{
    if(!same)return;
    await showDialog<void>(context:context,barrierDismissible:false,builder:(_)=>_PriceEditDialog(
      data:data,save:(retail,wholesale)=>FamilyApi.updateProductPrices(householdId:household,actor:actor,id:id,retail:retail,wholesale:wholesale,expected:data)));
  }
  @override Widget build(BuildContext context){
    final content=StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:products,builder:(context,p)=>
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stock,builder:(context,s){
        if(!same)return const Center(child:Text('Đăng nhập lại để xem bảng giá.'));
        if(p.hasError||s.hasError)return const Center(child:Text('Không tải được bảng giá hoặc tồn kho. Hãy kiểm tra kết nối.'));
        if(!p.hasData||!s.hasData)return const Center(child:CircularProgressIndicator());
        final stocks={for(final d in s.data!.docs)d.id:d.data()};
        final catalog=p.data!.docs;
        final cached=[p.data!,s.data!].any((x)=>x.metadata.isFromCache||x.metadata.hasPendingWrites);
        final rows=CustomerSearch.ordered(catalog.where((d)=>!inStock||((StockQuantity.from(stocks[d.id]).physical??0)>0)),query,
          name:(d)=>'${d.data()['name']??d.id}',extra:(d)=>'${d.data()['category']??''}');
        final prices=rows.map((d){
          final data=d.data(),q=StockQuantity.from(stocks[d.id]);
          final retail=(data['retailVnd'] as num?)?.round()??0,wholesale=FamilyApi.wholesalePrice(data);
          return PriceRow(id:d.id,name:'${data['name']??d.id}',unit:'${data['baseUnit']??'kg'}',
            retail:retail>0?retail:null,wholesale:wholesale>0||data['wholesaleConfigured']==true?wholesale:null,
            physical:q.physical,available:q.available,
            tierThreshold:(data['retailThresholdMilli'] as num?)?.toInt()??0,tierPrice:(data['retailThresholdVnd'] as num?)?.toInt()??0,
            fallbackWholesale:data['wholesaleConfigured']!=true&&((data['wholesaleVnd'] as num?)??0)<=0&&retail>0);
        }).toList();
        return ListView(padding:const EdgeInsets.all(8),children:[
          if(widget.embedded)Text('Bảng giá hải sản',style:Theme.of(context).textTheme.titleLarge),
          Wrap(spacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
            ChoiceChip(label:const Text('Còn trong kho'),selected:inStock,onSelected:(_)=>setState(()=>inStock=true)),
            ChoiceChip(label:const Text('Tất cả'),selected:!inStock,onSelected:(_)=>setState(()=>inStock=false)),
            TextButton.icon(onPressed:cached||prices.isEmpty?null:()=>showPriceExport(context,prices,sessionValid:()=>same),icon:const Icon(Icons.file_download_outlined,size:19),label:const Text('Xuất giá')),
          ]),
          TextField(onChanged:(v)=>setState(()=>query=v),decoration:const InputDecoration(isDense:true,prefixIcon:Icon(Icons.search),hintText:'Tìm hải sản hoặc nhóm')),
          const SizedBox(height:6),
          Text('${rows.length} mặt hàng · Giá lẻ / Giá sỉ (đ / đơn vị) · Tồn thực tế: Kho',style:const TextStyle(fontSize:11,color:Colors.blueGrey)),
          if(cached)const Text('Dữ liệu đệm, chưa xác nhận số mới nhất.',style:TextStyle(color:Colors.orange,fontSize:12))
          else if(prices.isNotEmpty)const Text('Chạm tên hải sản để sửa giá.',style:TextStyle(fontSize:11,color:Colors.blueGrey)),
          const SizedBox(height:4),
          if(prices.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('Không tìm thấy mặt hàng phù hợp.',textAlign:TextAlign.center))
          else CompactPriceTable(rows:prices,onEdit:cached?null:(id)=>_edit(id,rows.firstWhere((d)=>d.id==id).data())),
        ]);
      }));
    if(widget.embedded)return content;
    return Scaffold(appBar:AppBar(title:const Text('Bảng giá hải sản')),body:content);
  }

}

class _PriceEditDialog extends StatefulWidget{
  const _PriceEditDialog({required this.data,required this.save});
  final Map<String,dynamic> data;
  final Future<void> Function(int,int) save;
  @override State<_PriceEditDialog> createState()=>_PriceEditDialogState();
}
class _PriceEditDialogState extends State<_PriceEditDialog>{
  late final retail=MoneyController(text:widget.data['retailVnd']??0);
  late final wholesale=MoneyController(text:FamilyApi.wholesalePrice(widget.data));
  bool busy=false;String? error;
  @override void dispose(){retail.dispose();wholesale.dispose();super.dispose();}
  Future<void> save()async{
    if(busy)return;
    setState((){busy=true;error=null;});
    try{
      if(retail.text.trim().isEmpty||wholesale.text.trim().isEmpty)throw StateError('Nhập giá lẻ và giá sỉ.');
      await widget.save(parseOrderAmount(retail.text,'Giá lẻ'),parseOrderAmount(wholesale.text,'Giá sỉ'));
      if(mounted)Navigator.pop(context);
    }catch(e){if(mounted)setState((){busy=false;error='$e';});}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy,child:AlertDialog(
    title:Text('${widget.data['name']??'Sửa giá'}'),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      FieldCaption(label:'Giá lẻ (đ / đơn vị chuẩn)',child:TextField(controller:retail,enabled:!busy,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()],decoration:const InputDecoration())),
      const SizedBox(height:12),
      FieldCaption(label:'Giá sỉ (đ / đơn vị chuẩn)',child:TextField(controller:wholesale,enabled:!busy,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()],decoration:const InputDecoration())),
      if(error!=null)Text(error!,style:const TextStyle(color:Colors.red)),
    ])),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:const Text('Đóng')),FilledButton(onPressed:busy?null:save,child:Text(busy?'Đang lưu…':'Lưu giá'))],
  ));
}

class BackupInspectionScreen extends StatefulWidget {
  const BackupInspectionScreen({super.key});
  @override State<BackupInspectionScreen> createState()=>_BackupInspectionState();
}
class _BackupInspectionState extends State<BackupInspectionScreen> {
  String result='Chọn file sao lưu JSON để kiểm tra trước khi khôi phục.';
  Future<void> inspect() async {
    try {
      final file=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);
      if(file==null)return;
      final bytes=file.files.single.bytes;
      if(bytes==null)throw StateError('Không đọc được file: hãy chọn bản sao lưu nhỏ hơn hoặc cho phép đọc file.');
      final json=jsonDecode(utf8.decode(bytes));
      if(json is! Map<String,dynamic>)throw const FormatException('Cấu trúc JSON không hợp lệ');
      if(json['householdId']!=FamilyApi.household)throw StateError('File thuộc hộ gia đình khác, không được nhập');
      final required=['products','customers','suppliers','stock','balances','documents'];
      for(final key in required){if(json[key] is! List)throw FormatException('Thiếu hoặc sai trường $key');}
      if(!mounted)return;
      setState(()=>result='File hợp lệ về cấu trúc cơ bản. Phiên bản: ${json['schemaVersion']}\nNgày xuất: ${json['exportedAt']}\n'+required.map((key)=>'$key: ${(json[key] as List).length} bản ghi').join('\n')+'\n\nChưa thực hiện ghi dữ liệu. Khôi phục online đang khóa để tránh ghi đè và sai lệch công nợ.');
    }catch(e){if(mounted)setState(()=>result='Không thể kiểm tra: $e');}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Kiểm tra bản sao lưu')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('Chỉ đọc và kiểm tra cấu trúc bản sao lưu. Khôi phục lên dữ liệu đang có giao dịch bị khóa cho đến khi có cơ chế bảo trì và đối chiếu an toàn.'))),
    const SizedBox(height:12),FilledButton.icon(onPressed:inspect,icon:const Icon(Icons.upload_file_outlined),label:const Text('Chọn file JSON để kiểm tra')),
    const SizedBox(height:16),SelectableText(result),
  ]));
}
