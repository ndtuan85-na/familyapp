import 'field_caption.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'inventory_report.dart';
import 'v2_api.dart';
import 'sales_export.dart';
import 'debt_statement.dart';
class InventoryReportScreen extends StatefulWidget {
 const InventoryReportScreen({super.key});
 @override State<InventoryReportScreen> createState()=>_InventoryReportScreenState();
}
class _InventoryReportScreenState extends State<InventoryReportScreen>{
 late final docs=FamilyApi.collection('documents').snapshots(includeMetadataChanges:true);
 late final products=FamilyApi.collection('products').snapshots(includeMetadataChanges:true);
 late final stock=FamilyApi.collection('stock').snapshots(includeMetadataChanges:true);
 late DateTimeRange period=_range('Tháng này');
 String search='',filter='Tất cả';
 DateTimeRange _range(String k){final n=DateTime.now(),t=DateTime(n.year,n.month,n.day);return DateTimeRange(start:switch(k){'Hôm nay'=>t,'Tuần này'=>DateTime(t.year,t.month,t.day-t.weekday+1),'Năm nay'=>DateTime(t.year),'Tháng trước'=>DateTime(t.year,t.month-1),_=>DateTime(t.year,t.month)},end:k=='Tháng trước'?DateTime(t.year,t.month,0):t);}
 String q(int n)=>NumberFormat('0.###','vi_VN').format(n/1000);
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Nhập – xuất – tồn')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:docs,builder:(context,d)=>StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:products,builder:(context,p)=>StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stock,builder:(context,s){
 if(d.hasError||p.hasError||s.hasError)return const Center(child:Text('Không tải được dữ liệu kho.'));
 if(!d.hasData||!p.hasData||!s.hasData)return const Center(child:CircularProgressIndicator());
 final report=InventoryReport({for(final x in d.data!.docs)x.id:x.data()},period.start,DateTime(period.end.year,period.end.month,period.end.day+1),(x)=>x is Timestamp?x.toDate():null);
 final names={for(final x in p.data!.docs)x.id:x.data()};final actual={for(final x in s.data!.docs)x.id:stockInt(x.data()['qtyMilli'])};
 final ids={...report.rows.keys,...actual.keys}.toList()..sort((a,b)=>'${names[a]?['name']??a}'.compareTo('${names[b]?['name']??b}'));
 final mismatch=ids.where((id)=>(report.rows[id]?.all??0)!=(actual[id]??0)).length;
 final cached=[d.data!,p.data!,s.data!].any((x)=>x.metadata.isFromCache||x.metadata.hasPendingWrites);
 final visible=ids.where((id){final r=report.rows[id]??InventoryRow();return '${names[id]?['name']??id}'.toLowerCase().contains(search.toLowerCase())&&(filter=='Tất cả'||(filter=='Còn tồn'&&r.closing>0)||(filter=='Có phát sinh'&&(r.purchased+r.sold+r.customerReturn+r.supplierReturn+r.internalUse)>0));}).toList();
 final label='${DateFormat('dd/MM/yyyy').format(period.start)} – ${DateFormat('dd/MM/yyyy').format(period.end)}';
 return ListView(padding:const EdgeInsets.all(12),children:[
 Wrap(spacing:6,children:[for(final k in ['Hôm nay','Tuần này','Tháng này','Tháng trước','Năm nay'])ActionChip(label:Text(k),onPressed:()=>setState(()=>period=_range(k))),ActionChip(label:const Text('Chọn kỳ'),onPressed:()async{final v=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime.now(),initialDateRange:period);if(v!=null&&mounted)setState(()=>period=v);})]),Text(label),
 const Text('Theo ngày ghi sổ; đơn chưa giao không tính. Phiếu nhập đã sửa được tính theo nội dung mới nhất.'),
 if(cached)const Text('Dữ liệu đệm/chờ đồng bộ – chưa xác minh.',style:TextStyle(color:Colors.orange)),
 if(mismatch>0||report.skipped>0)Text('Cần đối soát: $mismatch mặt hàng lệch tồn hiện tại, ${report.skipped} dòng/chứng từ thiếu dữ liệu. Không dùng số liệu này để chốt kho.',style:const TextStyle(color:Colors.red)),
 FieldCaption(label: 'Tìm hải sản', child: TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search)),onChanged:(v)=>setState(()=>search=v))),
 Wrap(spacing:6,children:[for(final k in ['Tất cả','Còn tồn','Có phát sinh'])ChoiceChip(label:Text(k),selected:filter==k,onSelected:(_)=>setState(()=>filter=k))]),
 OutlinedButton.icon(icon:const Icon(Icons.download),label:const Text('Xuất CSV mở bằng Excel'),onPressed:()async{final out=StringBuffer('\uFEFF');out.writeln(debtCsvCell('$label | ${cached?'Dữ liệu đệm':'Máy chủ'} | Lệch: $mismatch | Thiếu: ${report.skipped}'));out.writeln('Mặt hàng,Đơn vị,Tồn đầu,Nhập,Xuất bán,Khách trả nhập kho,Trả NCC,Xuất dùng biếu,Tồn cuối,Tồn hiện tại,Chênh lệch lịch sử');for(final id in visible){final r=report.rows[id]??InventoryRow();out.writeln([debtCsvCell('${names[id]?['name']??id}'),debtCsvCell('${names[id]?['baseUnit']??''}'),for(final n in [r.opening,r.purchased,r.sold,r.customerReturn,r.supplierReturn,r.internalUse,r.closing,actual[id]??0,(actual[id]??0)-r.all])n/1000].join(','));}try{await exportSalesCsv('nhap_xuat_ton.csv',out.toString());}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}),
 for(final id in visible)Builder(builder:(context){final r=report.rows[id]??InventoryRow();return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${names[id]?['name']??id} (${names[id]?['baseUnit']??'?'})',style:Theme.of(context).textTheme.titleMedium),Wrap(spacing:16,runSpacing:8,children:[Text('Tồn đầu: ${q(r.opening)}'),Text('Nhập: ${q(r.purchased)}'),Text('Xuất bán: ${q(r.sold)}'),Text('Khách trả: ${q(r.customerReturn)}'),Text('Trả NCC: ${q(r.supplierReturn)}'),Text('Xuất dùng/biếu: ${q(r.internalUse)}')]),Text('Tồn cuối: ${q(r.closing)}',style:const TextStyle(fontWeight:FontWeight.bold)),if(r.all!=(actual[id]??0))Text('Lệch lịch sử: ${q((actual[id]??0)-r.all)}',style:const TextStyle(color:Colors.red))])));}),
 ]);
 }))));
}
