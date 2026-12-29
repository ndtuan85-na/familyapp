import 'money_input.dart';
import 'quick_supplier_form.dart';
import 'customer_search.dart';
import 'field_caption.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'cloud_sync.dart';
import 'order_amount.dart';
import 'v2_api.dart';

class PurchaseEditScreen extends StatefulWidget {
  const PurchaseEditScreen({super.key, required this.orderId});
  final String orderId;
  @override
  State<PurchaseEditScreen> createState() => _PurchaseEditScreenState();
}

class _PurchaseEditScreenState extends State<PurchaseEditScreen> {
  final owner = CloudSync.instance.currentUser?.uid;
  final household = CloudSync.instance.householdId;
  final editId = const Uuid().v4();
  final paid = MoneyController(), fee = MoneyController(), discount=MoneyController();
  final quantities = <TextEditingController>[], prices = <MoneyController>[];
  List<Map<String,dynamic>> lines = [], suppliers = [];
  Map<String,dynamic>? order;
  DateTime date = DateTime.now();
  String? party, error;
  bool loading=true, saving=false;
  bool get validSession => owner!=null && household!=null &&
      CloudSync.instance.currentUser?.uid==owner && CloudSync.instance.householdId==household;
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() {
    paid.dispose(); fee.dispose(); discount.dispose();
    for(final c in [...quantities,...prices]) { c.dispose(); }
    super.dispose();
  }
  Future<void> _load() async {
    try {
      if(!validSession) throw StateError('Đăng nhập lại trước khi sửa.');
      final row = await FamilyApi.purchaseForEdit(widget.orderId);
      if(!validSession) throw StateError('Phiên đăng nhập đã thay đổi.');
      final people=await FamilyApi.collection('suppliers').get(const GetOptions(source:Source.server));
      if(!mounted) return;
      if(!validSession) throw StateError('Phiên đăng nhập đã thay đổi.');
      lines=(row['lines'] as List).map((v)=>Map<String,dynamic>.from(v as Map)).toList();
      suppliers=people.docs.map((d)=>{'id':d.id,...d.data()}).toList();
      party=row['counterpartyId'] as String;
      if(!suppliers.any((s)=>s['id']==party)) throw StateError('Nhà cung cấp không còn tồn tại.');
      date=(row['scheduledAt'] as Timestamp?)?.toDate().toLocal()??DateTime.now();
      paid.setAmount(row['paidVnd']??0); fee.setAmount(row['feeVnd']??0); discount.setAmount(row['discountVnd']??0);
      for(final l in lines) {
        quantities.add(TextEditingController(text:((l['quantityMilli'] as num)/1000).toStringAsFixed(3)));
        prices.add(MoneyController(text:l['unitPrice']));
      }
      setState((){order=row;loading=false;});
    } catch(e) { if(mounted)setState((){error='$e';loading=false;}); }
  }
  int? _total() {
    try {
      final gross=orderGross([for(var i=0;i<lines.length;i++)orderLineTotal(parseOrderQuantity(quantities[i].text,'Số lượng'),parseOrderAmount(prices[i].text,'Đơn giá'))]);
      final d=parseOrderAmount(discount.text,'Giảm giá');if(d>gross)return null;
      return orderGross([gross-d,parseOrderAmount(fee.text,'Chi phí')]);
    } catch(_) {return null;}
  }
  Future<void> _pickDate() async {
    final d=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));
    if(d==null||!mounted)return;
    final t=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(date));
    if(!mounted||t==null)return;
    setState(()=>date=DateTime(d.year,d.month,d.day,t.hour,t.minute));
  }
  Future<Map<String,String>?> _addSupplier(BuildContext dialogContext,String query)async{
    if(saving||!validSession||!mounted)return null;
    final id=const Uuid().v4();
    return showQuickSupplier(dialogContext,query:query,save:(name,phone,address){
      if(!validSession||!mounted)throw StateError('Đăng nhập lại trước khi sửa.');
      return FamilyApi.createSupplierForPurchase(expectedHousehold:household!,expectedActor:owner!,
        id:id,name:name,phone:phone,address:address);
    });
  }
  void _selectSupplier(Map<String,String>? result){
    if(result==null||!mounted||!validSession)return;
    setState((){
      if(!suppliers.any((s)=>s['id']==result['id']))suppliers.add(result);
      party=result['id'];
    });
  }
  String _supplierLabel(){
    for(final s in suppliers){if(s['id']==party)return '${s['name']??s['id']}';}
    return 'Tìm nhà cung cấp';
  }
  Future<void> _pickSupplier()async{
    final result=await chooseSupplier(context,[for(final s in suppliers){
      'id':'${s['id']}','name':'${s['name']??s['id']}','phone':'${s['phone']??''}',
    }],onAdd:_addSupplier);
    _selectSupplier(result);
  }

  Future<void> _save() async {
    if(saving||!validSession||order==null)return;
    setState((){saving=true;error=null;});
    try {
      final edited=<Map<String,dynamic>>[];
      for(var i=0;i<lines.length;i++){
        edited.add({...lines[i],'quantityMilli':parseOrderQuantity(quantities[i].text,'Số lượng dòng ${i+1}'),
          'unitPrice':parseOrderAmount(prices[i].text,'Đơn giá dòng ${i+1}')});
      }
      await FamilyApi.editPurchase(widget.orderId,{'editId':editId,'revision':order!['revision']??0,
        'counterpartyId':party,'scheduledAt':date.toIso8601String(),'lines':edited,
        'paidVnd':parseOrderAmount(paid.text,'Đã trả'),'feeVnd':parseOrderAmount(fee.text,'Chi phí'),'discountVnd':parseOrderAmount(discount.text,'Giảm giá')});
      if(mounted)Navigator.pop(context,true);
    } catch(e){if(mounted)setState(()=>error='$e');}
    finally {if(mounted)setState(()=>saving=false);}
  }
  @override
  Widget build(BuildContext context) {
    final total=_total();
    return Scaffold(appBar:AppBar(title:const Text('Sửa phiếu nhập')),
      body:loading?const Center(child:CircularProgressIndicator()):order==null?
        Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.lock_outline,size:40), const SizedBox(height:12),
          Text(error??'Không thể sửa phiếu.',textAlign:TextAlign.center),
          const SizedBox(height:12),FilledButton(onPressed:()=>Navigator.pop(context),child:const Text('Quay lại')),
        ]))):
        ListView(padding:const EdgeInsets.all(16),children:[
          const Text('Chỉ sửa phiếu chưa phát sinh giao dịch tồn kho hoặc thanh toán công nợ sau khi nhập. Lịch sử trước khi sửa được lưu.'),
          const SizedBox(height:12),
          FieldCaption(label: 'Nhà cung cấp', child: OutlinedButton.icon(
            onPressed:saving?null:_pickSupplier,icon:const Icon(Icons.storefront_outlined),
            label:Text(_supplierLabel(),overflow:TextOverflow.ellipsis))),
          Align(alignment:Alignment.centerLeft,child:TextButton.icon(
            onPressed:saving?null:()async=>_selectSupplier(await _addSupplier(context,'')),
            icon:const Icon(Icons.person_add_alt_1_outlined),label:const Text('Thêm nhà cung cấp'))),
          const SizedBox(height:10),
          OutlinedButton.icon(onPressed:saving?null:_pickDate,icon:const Icon(Icons.calendar_today),label:Text('Ngày nhập: ${DateFormat('dd/MM/yyyy HH:mm').format(date)}')),
          for(var i=0;i<lines.length;i++)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${lines[i]['productName']??lines[i]['productId']} · ${lines[i]['unit']}',style:const TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:8),
            FieldCaption(label: 'Số lượng', child: TextField(controller:quantities[i],enabled:!saving,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(),onChanged:(_)=>setState((){}))),
            const SizedBox(height:8),
            FieldCaption(label: 'Đơn giá nhập (đ)', child: TextField(controller:prices[i],enabled:!saving,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],decoration:const InputDecoration(),onChanged:(_)=>setState((){}))),
          ]))),
          FieldCaption(label: 'Phí nhà cung cấp (đ)', child: TextField(controller:fee,enabled:!saving,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],decoration:const InputDecoration(),onChanged:(_)=>setState((){}))),
          const SizedBox(height:8),
          FieldCaption(label: 'Giảm giá nhập (đ)', child: TextField(controller:discount,enabled:!saving,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],decoration:const InputDecoration(),onChanged:(_)=>setState((){}))),
          const SizedBox(height:8),
          const Text('Chênh lệch tiền trả khi sửa phiếu được ghi vào quỹ tài khoản đang thao tác. Kiểm tra khoản thực trả hoặc nhận lại trước khi lưu.'),
          FieldCaption(label: 'Đã trả NCC khi nhập (đ)', child: TextField(controller:paid,enabled:!saving,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],decoration:const InputDecoration())),
          const SizedBox(height:12),
          Text('Tổng tiền sau sửa: ${total==null?"—":NumberFormat.decimalPattern('vi_VN').format(total)} đ',style:const TextStyle(fontWeight:FontWeight.w700)),
          const Text('Không đổi mã hàng/đơn vị, không thêm hoặc xóa dòng. Nếu sai mặt hàng, xử lý bằng chứng từ thích hợp.'),
          if(error!=null)Padding(padding:const EdgeInsets.only(top:10),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
          const SizedBox(height:12),
          FilledButton.icon(onPressed:saving||total==null?null:_save,icon:const Icon(Icons.save_outlined),label:Text(saving?'Đang lưu…':'Lưu sửa phiếu')),
        ]),
    );
  }
}
