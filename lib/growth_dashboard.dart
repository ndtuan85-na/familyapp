import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'v2_api.dart';
import 'cloud_sync.dart';
import 'dashboard_metrics.dart';

class GrowthDashboard extends StatefulWidget {
  const GrowthDashboard({super.key});
  @override State<GrowthDashboard> createState()=>_GrowthDashboardState();
}
class _GrowthDashboardState extends State<GrowthDashboard>{
  late final owner=CloudSync.instance.currentUser?.uid;
  late final household=CloudSync.instance.householdId;
  late final stream=FamilyApi.collection('documents').snapshots();
  int months=6;
  String money(int v)=>'${NumberFormat.decimalPattern('vi_VN').format(v)} đ';
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Phân tích kinh doanh')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s){
    if(owner!=CloudSync.instance.currentUser?.uid||household!=CloudSync.instance.householdId)return const Center(child:Text('Phiên đăng nhập đã đổi'));
    if(s.hasError)return const Center(child:Text('Không đọc được dữ liệu'));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final now=DateTime.now();
    final buckets=<String,List<int>>{};
    final actors=<String,List<int>>{};
    for(var i=months-1;i>=0;i--){final d=DateTime(now.year,now.month-i);buckets[DateFormat('yyyy-MM').format(d)]=[0,0,0];}
    for(final doc in s.data!.docs){final r=doc.data();if(r['status']!='posted')continue;
      final stamp=r['createdAt'];if(stamp is! Timestamp)continue;
      final b=buckets[DateFormat('yyyy-MM').format(stamp.toDate().toLocal())];if(b==null)continue;
      final kind=r['kind'];final paid=amount(r['paidVnd']);final actor='${r['createdBy']??''}';
      final a=actors.putIfAbsent(actor,()=>[0,0]);
      if(kind=='sale'){
        final lines=(r['lines'] is List?r['lines'] as List:const []).whereType<Map>();
        b[0]+=lines.fold<int>(0,(n,l)=>n+amount(l['total']))+amount(r['surchargeVnd'])-amount(r['discountVnd']);
        b[1]+=lines.fold<int>(0,(n,l)=>n+amount(l['cogsVnd']));
        if(r.containsKey('deliveryPaidVnd')){a[0]+=amount(r['deliveryPaidVnd']);actors.putIfAbsent('${r['advanceRecordedBy']??''}',()=>[0,0])[0]+=amount(r['advancePaidVnd']);}else{actors.putIfAbsent('',()=>[0,0])[0]+=paid;}
      }else if(kind=='saleReturn'){b[0]-=amount(r['refundVnd']);b[1]-=amount(r['cogsReversedVnd']);}
      else if(kind=='expense'){b[2]+=amount(r['amountVnd']);}
      else if(kind=='collect'){a[0]+=paid;}else if(kind=='purchase'||kind=='paySupplier'){a[1]+=paid;}
    }
    final total=buckets.values.fold<List<int>>([0,0,0],(a,b)=>[a[0]+b[0],a[1]+b[1],a[2]+b[2]]);
    final max=buckets.values.fold<int>(1,(a,b)=>b[0]>a?b[0]:a);
    return ListView(padding:const EdgeInsets.all(16),children:[
      if(s.data!.metadata.isFromCache)const Text('Dữ liệu đệm, chưa xác nhận máy chủ'),
      Wrap(spacing:8,children:[for(final n in [3,6,12])ChoiceChip(label:Text('$n tháng'),selected:months==n,onSelected:(_)=>setState(()=>months=n))]),
      for(final e in {'Doanh thu':total[0],'Giá vốn':total[1],'Chi phí ghi nhận':total[2],'Lợi nhuận tạm tính':total[0]-total[1]-total[2]}.entries)Card(child:ListTile(title:Text(e.key),subtitle:Text(money(e.value),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)))),
      const Text('Doanh thu theo tháng',style:TextStyle(fontWeight:FontWeight.bold)),
      for(final e in buckets.entries)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${e.key}: ${money(e.value[0])}'),LinearProgressIndicator(value:(e.value[0]/max).clamp(0.0,1.0).toDouble()),Text('Lợi nhuận tạm tính: ${money(e.value[0]-e.value[1]-e.value[2])}')])),
      const SizedBox(height:16),const Text('Thu / trả theo người ghi nhận (chưa phải số dư quỹ)'),
      for(final e in actors.entries)Card(child:ListTile(title:Text(e.key==owner?'Bạn':e.key.isEmpty?'Chưa xác định người thu cũ':'Thành viên khác'),subtitle:Text('Thu: ${money(e.value[0])}\nTrả NCC: ${money(e.value[1])}'))),
      const Text('Khoản ứng trước được tính theo tháng giao hàng; chi phí theo ngày ghi sổ. Chưa bao gồm mọi khoản hoàn tiền và chuyển quỹ.')
    ]);
  }));
}
