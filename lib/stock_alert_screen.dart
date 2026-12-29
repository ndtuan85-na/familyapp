import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'cloud_sync.dart';
import 'customer_search.dart';
import 'status_style.dart';
import 'stock_alerts.dart';

typedef _Rows = QuerySnapshot<Map<String, dynamic>>;

class StockAlertScreen extends StatefulWidget {
  const StockAlertScreen({super.key});
  @override
  State<StockAlertScreen> createState() => _StockAlertScreenState();
}

class _StockAlertScreenState extends State<StockAlertScreen> {
  final sync = CloudSync.instance;
  late final String? owner, household;
  late final Stream<_Rows> products = _stream('products');
  late final Stream<_Rows> stock = _stream('stock');
  late final Stream<_Rows> documents = _stream('documents');
  Timer? clock;
  String query = '';
  bool attentionOnly = false;
  bool get valid => owner != null && household != null &&
      owner == sync.currentUser?.uid && household == sync.householdId;
  Stream<_Rows> _stream(String name) => FirebaseFirestore.instance
      .collection('households').doc(household!).collection(name)
      .snapshots(includeMetadataChanges:true);
  @override
  void initState() {
    super.initState();
    // Capture identity before subscribing; never switch household on this screen.
    owner = sync.currentUser?.uid;
    household = sync.householdId;
    sync.sessionRevision.addListener(_sessionChanged);
    clock = Timer.periodic(const Duration(minutes:1), (_) => _sessionChanged());
  }
  void _sessionChanged() { if (mounted) setState(() {}); }
  @override
  void dispose() {
    clock?.cancel();
    sync.sessionRevision.removeListener(_sessionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('Cảnh báo kho hàng')),
    body: !valid ? const Center(child:Text('Đăng nhập lại để xem kho chung.')) :
    StreamBuilder<_Rows>(stream:products,builder:(context,p) =>
      StreamBuilder<_Rows>(stream:stock,builder:(context,s) =>
        StreamBuilder<_Rows>(stream:documents,builder:(context,d) {
          if ([p,s,d].any((x)=>x.hasError)) {
            return const Center(child:Padding(padding:EdgeInsets.all(20),
                child:Text('Chưa tải được dữ liệu kho. Kiểm tra mạng và quyền đồng bộ.')));
          }
          if (!p.hasData || !s.hasData || !d.hasData) {
            return const Center(child:CircularProgressIndicator());
          }
          final ps=p.data!, ss=s.data!, ds=d.data!;
          final snapshots=[ps,ss,ds];
          if (snapshots.any((x)=>x.metadata.isFromCache && x.docs.isEmpty)) {
            return const Center(child:Padding(padding:EdgeInsets.all(20),
                child:Text('Chưa có đủ dữ liệu kho trên thiết bị. Kết nối mạng để kiểm tra.')));
          }
          final cached=snapshots.any((x)=>x.metadata.isFromCache||x.metadata.hasPendingWrites);
          final rows=stockAlertRows(
            products:{for(final x in ps.docs)x.id:x.data()},
            stocks:{for(final x in ss.docs)x.id:x.data()},
            documents:ds.docs.map((x)=>x.data()),
            now:DateTime.now(),
            dateOf:(value)=>value is Timestamp?value.toDate().toLocal():null,
          );
          final count=rows.where((r)=>r.needsAttention).length;
          final visible=rows.where((r)=>(!attentionOnly||r.needsAttention) &&
            CustomerSearch.matches(r.name,'',query,extra:r.unit)).toList();
          return ListView(padding:const EdgeInsets.fromLTRB(12,8,12,24),children:[
            Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Text('$count mặt hàng cần chú ý · ${rows.length} mặt hàng theo dõi',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800)),
              const SizedBox(height:8),
              const Text('Sắp hết: còn ≤ 1 đơn vị chuẩn. Tồn lâu: từ 15 ngày không nhập/xuất thực tế.',style:TextStyle(fontSize:13)),
              if(cached)const Padding(padding:EdgeInsets.only(top:8),child:Text('Dữ liệu đệm/chờ đồng bộ. Cảnh báo có thể chưa mới nhất.',style:TextStyle(color:Color(0xff8b4b00)))),
              const SizedBox(height:10),
              TextField(onChanged:(v)=>setState(()=>query=v),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Tìm mặt hàng')),
              const SizedBox(height:8),
              Wrap(spacing:8,runSpacing:4,children:[
                ChoiceChip(label:const Text('Tất cả'),selected:!attentionOnly,onSelected:(_)=>setState(()=>attentionOnly=false)),
                ChoiceChip(label:const Text('Cần chú ý'),selected:attentionOnly,onSelected:(_)=>setState(()=>attentionOnly=true)),
              ]),
            ]))),
            if(visible.isEmpty)const Card(child:ListTile(title:Text('Không có mặt hàng phù hợp.'))),
            for(final row in visible) StockAlertCard(row:row),
            const SizedBox(height:8),
            const Text('Chỉ theo dõi mặt hàng đã phát sinh kho. Tồn lâu là số ngày từ lần nhập/xuất đã ghi sổ gần nhất, không phải hạn sử dụng của từng lô. Tồn có thể bán đã trừ lượng giữ cho đơn chưa giao.',style:TextStyle(fontSize:12,color:Colors.grey)),
          ]);
        }),
      ),
    ),
  );
}

/// Separate read-only presentation for narrow screens and widget tests.
class StockAlertCard extends StatelessWidget {
  const StockAlertCard({super.key,required this.row});
  final StockAlertRow row;
  String qty(int? value) => value==null?'Chưa rõ':'${NumberFormat('0.###','vi_VN').format(value/1000)} ${row.unit}';
  @override
  Widget build(BuildContext context) {
    final level=row.quantity.level;
    final (label,tone,icon)=switch(level){
      StockLevel.inconsistent=>('Cần đối chiếu',StatusTone.urgent,Icons.warning_amber_rounded),
      StockLevel.soldOut=>('Hết hàng',StatusTone.urgent,Icons.error_outline),
      StockLevel.reserved=>('Đã giữ hết',StatusTone.attention,Icons.lock_outline),
      StockLevel.low=>('Sắp hết',StatusTone.urgent,Icons.error_outline),
      StockLevel.normal=>row.slow?('Tồn lâu',StatusTone.attention,Icons.schedule):
        row.unknownAge?('Thiếu lịch sử',StatusTone.neutral,Icons.info_outline):
        ('Đủ hàng',StatusTone.success,Icons.check_circle_outline),
    };
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:
      Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Icon(icon,color:StatusPill.colors(tone).$2,size:22),
          const SizedBox(width:8),
          Expanded(child:Text(row.name,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:16))),
        ]),
        Padding(padding:const EdgeInsets.only(left:30,top:4),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Tồn có thể bán: ${qty(row.quantity.available)}',style:const TextStyle(fontWeight:FontWeight.w600)),
          if((row.quantity.held??0)>0)Text('Tồn kho: ${qty(row.quantity.physical)} · giữ: ${qty(row.quantity.held)}'),
          if(row.slow)Text('Không nhập/xuất: ${row.idleDays} ngày',style:const TextStyle(color:Color(0xff8b4b00))),
          if(row.unknownAge)const Text('Chưa xác minh ngày nhập/xuất gần nhất.',style:TextStyle(color:Colors.grey,fontSize:12)),
          const SizedBox(height:7),
          Wrap(spacing:6,runSpacing:4,children:[
            StatusPill(label,tone,icon),
            if(row.slow&&level!=StockLevel.normal)const StatusPill('Tồn lâu',StatusTone.attention,Icons.schedule),
          ]),
        ])),
      ]),
    ));
  }
}
