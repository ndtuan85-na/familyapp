import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'v2_api.dart';
import 'cloud_sync.dart';
import 'dashboard_metrics.dart';
import 'money_input.dart';

class GrowthDashboard extends StatefulWidget {
  const GrowthDashboard({super.key});
  @override State<GrowthDashboard> createState()=>_GrowthDashboardState();
}
class _GrowthDashboardState extends State<GrowthDashboard>{
  late final owner=CloudSync.instance.currentUser?.uid;
  late final household=CloudSync.instance.householdId;
  late final stream=FamilyApi.collection('documents').snapshots();
  int months=6;
  Future<void> editTarget(String key, Map<String,dynamic> old) async {
    final fields=['revenue','profit','orders'];
    final cs=[for(final f in fields)TextEditingController(text:(amount(old[f])==0?'':moneyText(old[f])))];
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
  String? selectedMonth;
  String money(int v)=>'${NumberFormat.decimalPattern('vi_VN').format(v)} đ';
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Phân tích kinh doanh')),body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:stream,builder:(context,s){
    if(owner!=CloudSync.instance.currentUser?.uid||household!=CloudSync.instance.householdId)return const Center(child:Text('Phiên đăng nhập đã đổi'));
    if(s.hasError)return const Center(child:Text('Không đọc được dữ liệu'));
    if(!s.hasData)return const Center(child:CircularProgressIndicator());
    final now=DateTime.now();
    final buckets=<String,List<int>>{};
    final products=<String,int>{};
    final adjustments=<String,int>{};
    for(var i=months-1;i>=0;i--){final d=DateTime(now.year,now.month-i);buckets[DateFormat('yyyy-MM').format(d)]=[0,0,0,0];}
    for(final doc in s.data!.docs){final r=doc.data();if(r['status']!='posted')continue;
      final stamp=r['createdAt'];if(stamp is! Timestamp)continue;
      final key=DateFormat('yyyy-MM').format(stamp.toDate().toLocal());
      final kind=r['kind'];
      if(kind=='expense'){final period='${r['periodKey']??''}';final target=period.length>=7?period.substring(0,7):key;final expenseBucket=buckets[target];if(expenseBucket!=null)expenseBucket[2]+=amount(r['amountVnd']);}
      final b=buckets[key];if(b==null)continue;
      if(kind=='sale'){
        b[3]++;
        final lines=(r['lines'] is List?r['lines'] as List:const []).whereType<Map>();
        b[0]+=lines.fold<int>(0,(n,l)=>n+amount(l['total']))+amount(r['surchargeVnd'])-amount(r['discountVnd']);
        b[1]+=lines.fold<int>(0,(n,l)=>n+amount(l['cogsVnd']));
        for(final l in lines){final name='${l['productName']??l['productId']??'Không rõ'}';products[name]=(products[name]??0)+amount(l['total']);}
      }else if(kind=='saleReturn'){b[0]-=amount(r['refundVnd']);b[1]-=amount(r['cogsReversedVnd']);}
      else if(kind=='purchaseReturn'){adjustments[key]=(adjustments[key]??0)+amount(r['profitAdjustmentVnd']);}
    }
    final purchaseAdjustment=adjustments.values.fold<int>(0,(a,b)=>a+b);
    final total=buckets.values.fold<List<int>>([0,0,0],(a,b)=>[a[0]+b[0],a[1]+b[1],a[2]+b[2]]);
    final max=buckets.values.fold<int>(1,(a,b)=>b[0]>a?b[0]:a);
    return ListView(padding:const EdgeInsets.all(16),children:[
      if(s.data!.metadata.isFromCache)const Text('Dữ liệu đệm, chưa xác nhận máy chủ'),
      Wrap(spacing:8,children:[for(final n in [3,6,12])ChoiceChip(label:Text('$n tháng'),selected:months==n,onSelected:(_)=>setState(()=>months=n))]),
      DropdownButton<String>(isExpanded:true,value:buckets.containsKey(selectedMonth)?selectedMonth:buckets.keys.last,items:[for(final k in buckets.keys)DropdownMenuItem(value:k,child:Text('Mục tiêu tháng $k'))],onChanged:(v)=>setState(()=>selectedMonth=v)),
      StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(stream:FamilyApi.collection('growthTargets').doc(buckets.containsKey(selectedMonth)?selectedMonth!:buckets.keys.last).snapshots(),builder:(context,t){
        final key=buckets.containsKey(selectedMonth)?selectedMonth!:buckets.keys.last;
        final targets=t.data?.data()??{};
        final b=buckets[key]!;
        final actual=[b[0],b[0]-b[1]-b[2]+(adjustments[key]??0),b[3]];
        final names=['Doanh thu','Lợi nhuận tạm tính','Đơn đã giao'];
        final keys=['revenue','profit','orders'];
        return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(children:[Expanded(child:Text('Mục tiêu $key',style:const TextStyle(fontWeight:FontWeight.bold))),IconButton(icon:const Icon(Icons.edit),onPressed:t.hasError||!t.hasData?null:()=>editTarget(key,targets))]),
          for(var i=0;i<keys.length;i++) ...[
            Text(names[i]),
            Text(amount(targets[keys[i]])>0?'${i==2?actual[i]:money(actual[i])} / ${i==2?amount(targets[keys[i]]):money(amount(targets[keys[i]]))} · ${(100*actual[i]/amount(targets[keys[i]])).toStringAsFixed(1)}%':'Chưa đặt mục tiêu'),
            if(amount(targets[keys[i]])>0)LinearProgressIndicator(value:(actual[i]/amount(targets[keys[i]])).clamp(0.0,1.0).toDouble()),
            const SizedBox(height:12),
          ],if(t.hasError)Text('Chưa đọc được mục tiêu. Hãy kiểm tra mạng và quyền đồng bộ.')
        ])));
      }),
      for(final e in {'Doanh thu':total[0],'Giá vốn':total[1],'Chi phí ghi nhận':total[2],'Điều chỉnh giá vốn trả NCC':purchaseAdjustment,'Lợi nhuận tạm tính':total[0]-total[1]-total[2]+purchaseAdjustment}.entries)Card(child:ListTile(title:Text(e.key),subtitle:Text(money(e.value),style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)))),
      const Text('Doanh thu theo tháng',style:TextStyle(fontWeight:FontWeight.bold)),
      for(final e in buckets.entries)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${e.key}: ${money(e.value[0])}'),LinearProgressIndicator(value:(e.value[0]/max).clamp(0.0,1.0).toDouble()),Text('Lợi nhuận tạm tính: ${money(e.value[0]-e.value[1]-e.value[2]+(adjustments[e.key]??0))}')])),
      const SizedBox(height:16),const Text('Dòng tiền thực tế từ sổ quỹ',style:TextStyle(fontWeight:FontWeight.bold)),
      StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:FamilyApi.collection('cashJournal').where('at',isGreaterThanOrEqualTo:Timestamp.fromDate(DateTime(now.year,now.month-months+1))).snapshots(),builder:(context,j){
        if(j.hasError)return Text('Chưa đọc được dòng tiền. Kiểm tra mạng và quyền đồng bộ.');
        if(!j.hasData)return const LinearProgressIndicator();
        final byMonth={for(final k in buckets.keys)k:[0,0]};
        for(final d in j.data!.docs){
          final r=d.data(),at=r['at'];if(at is! Timestamp || r['source']==null)continue;
          final k=DateFormat('yyyy-MM').format(at.toDate().toLocal()),b=byMonth[k];
          if(b==null)continue;
          final delta=amount(r['delta']);if(delta>=0){b[0]+=delta;}else{b[1]-=delta;}
        }
        return Column(children:[for(final e in byMonth.entries)Card(child:ListTile(title:Text(e.key),subtitle:Text('Thu: ${money(e.value[0])} · Chi: ${money(e.value[1])}')))]);
      }),
      const Text('Dòng tiền theo chứng từ mới; không tính chuyển quỹ, vốn đầu kỳ hoặc điều chỉnh thủ công là doanh thu.'),
      const SizedBox(height:16),const Text('Mặt hàng theo tiền hàng trước giảm giá và hoàn trả'),
      for(final e in (products.entries.toList()..sort((a,b)=>b.value.compareTo(a.value))).take(10))ListTile(title:Text(e.key),trailing:Text(money(e.value))),
      const Text('Doanh thu và lợi nhuận theo chứng từ đã giao; chi phí theo kỳ áp dụng. Số đơn là số chứng từ bán đã ghi sổ, kể cả đơn có trả hàng sau đó.')
    ]);
  }));
}
