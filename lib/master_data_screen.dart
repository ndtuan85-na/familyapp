import 'field_caption.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import 'balance_screen.dart';
import 'customer_search.dart';
import 'preorder_logic.dart';
import 'customer_group_picker.dart';
import 'customer_group_catalog.dart';
import 'phone_contacts_screen.dart';

import 'cloud_sync.dart';
import 'v2_api.dart';

class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({super.key, this.initialTab = 0, this.partnersOnly = false});
  final int initialTab;
  final bool partnersOnly;

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  late int tab = widget.initialTab.clamp(widget.partnersOnly?1:0, 2).toInt();
  late final String? owner, household;
  @override void initState(){super.initState();owner=CloudSync.instance.currentUser?.uid;household=CloudSync.instance.householdId;}
  bool get sameSession=>owner==CloudSync.instance.currentUser?.uid&&household==CloudSync.instance.householdId;
  final streams=<String,Stream<QuerySnapshot<Map<String,dynamic>>>>{};
  Stream<QuerySnapshot<Map<String,dynamic>>> _stream(String name)=>streams.putIfAbsent(name,()=>FamilyApi.collection(name).snapshots(includeMetadataChanges:true));
  bool busy = false;
  bool debtFirst=false;
  final search = TextEditingController();
  String groupFilter='';
  List<String> knownGroups=List.of(defaultCustomerGroups);

  static const kinds = ['products', 'customers', 'suppliers'];
  static const labels = ['Hải sản', 'Khách hàng', 'Nhà cung cấp'];

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void message(String value) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> addParty() => _partyForm();
  Future<void> _partyForm({String? id,Map<String,dynamic>? existing,Map<String,String>? contact}) async {
    if(busy||!sameSession)return;
    final selectedTab=tab, kind=kinds[selectedTab], customer=selectedTab==1;
    final original=existing??const <String,dynamic>{};
    final result=await showDialog<Map<String,String>>(context:context,builder:(_)=>_PartyForm(
      customer:customer,editing:id!=null,groups:knownGroups,initial:{
        'name':'${original['name']??contact?['name']??''}',
        'phone':'${original['phone']??contact?['phone']??''}',
        'address':'${original['address']??''}',
        'work':'${original['work']??''}',
        'group':customerGroup(original),
      },
    ));
    if(result==null||!mounted||!sameSession)return;
    setState(()=>busy=true);
    try{
      final key=result['phone']??'';
      if(key.isNotEmpty){
        final all=await FamilyApi.collection(kind).get(const GetOptions(source:Source.server));
        if(!mounted||!sameSession)return;
        final matches=all.docs.where((d)=>d.id!=id&&contactsSharePhone('${d.data()['phone']??''}',key)).toList();
        if(matches.isNotEmpty){
          final proceed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
            title:const Text('Số điện thoại đã có'),
            content:Text('Trùng số với: ${matches.map((d)=>d.data()['name']??d.id).join(', ')}. Chỉ lưu tiếp nếu là đối tác khác dùng chung số.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Quay lại')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Vẫn lưu'))],
          ));
          if(proceed!=true||!mounted||!sameSession)return;
        }
      }
      if(!sameSession||!mounted)return;
      // Keep the original ID so historical orders, balances and documents stay linked.
      await FamilyApi.master(kind,id??const Uuid().v4(),result,requireExisting:id!=null,expectedCustomerGroup:customer&&id!=null?customerGroup(original):null);
      message(id==null?'Đã thêm đối tác.':'Đã cập nhật thông tin đối tác.');
    }catch(e){message(_callableHelp(e,'Không lưu được'));}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> _assignGroup(String id,Map<String,dynamic> row) async {
    if(busy||!sameSession)return;
    final before=customerGroup(row);
    final next=await pickCustomerGroup(context,current:before,options:knownGroups,customerName:'${row['name']??'Khách hàng'}');
    if(next==null||!mounted||!sameSession)return;
    setState(()=>busy=true);
    try{await FamilyApi.changeCustomerGroup(id,before,next);message('Đã cập nhật nhóm khách: $next');}
    catch(e){message('Chưa cập nhật được nhóm: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> _addFromContact()async{
    final selectedTab=tab;
    final chosen=await Navigator.push<Map<String,String>>(context,MaterialPageRoute(builder:(_)=>const PhoneContactsScreen()));
    if(chosen==null||!mounted||!sameSession||selectedTab!=tab)return;
    await _partyForm(contact:chosen);
  }

  void _openPartyDebt(String id,Map<String,dynamic> row){
    Navigator.push(context,MaterialPageRoute(builder:(_)=>PartyDebtScreen(
      partyId:id,partyName:'${row['name']??id}',phone:'${row['phone']??''}',customer:tab==1,
    )));
  }

  Future<void> addProduct() async {
    final name = TextEditingController();
    final category = TextEditingController(text: 'Hải sản');
    final unit = TextEditingController(text: 'kg');
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Thêm hải sản'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          FieldCaption(label: 'Tên hải sản *', child: TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration())),
          FieldCaption(label: 'Nhóm', child: TextField(
              controller: category,
              decoration: const InputDecoration())),
          FieldCaption(label: 'Đơn vị chuẩn', child: TextField(
              controller: unit,
              decoration: const InputDecoration())),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, {
                    'name': name.text.trim(),
                    'category': category.text.trim(),
                    'unit': unit.text.trim()
                  }),
              child: const Text('Lưu')),
        ],
      ),
    );
    name.dispose();
    category.dispose();
    unit.dispose();
    if (result == null) return;
    if (result['name']!.isEmpty) {
      message('Bạn nhập tên hải sản trước nhé.');
      return;
    }
    setState(() => busy = true);
    try {
      await FamilyApi.master('products', const Uuid().v4(), {
        'name': result['name'],
        'category':
            result['category']!.isEmpty ? 'Hải sản' : result['category'],
        'baseUnit': result['unit']!.isEmpty ? 'kg' : result['unit'],
        'units': <String, dynamic>{},
      });
      message('Đã thêm hải sản.');
    } catch (e) {
      message(_callableHelp(e, 'Chưa thêm được hải sản'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> seedCatalog() async {
    setState(() => busy = true);
    try {
      final result = await FamilyApi.seedCatalog();
      message(
          'Đã thêm ${result['added'] ?? 0} mặt hàng Quỳnh Lưu; giữ nguyên ${result['skipped'] ?? 0} mặt hàng đã có.');
    } catch (e) {
      message(_callableHelp(e, 'Chưa nạp được danh mục'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteItem(String id, String name) async {
    final kind = kinds[tab];
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa khỏi danh mục?'),
        content: Text(tab == 0
            ? 'Xóa “$name”? Chỉ xóa được khi mặt hàng chưa có phiếu nhập/bán và không còn tồn kho.'
            : 'Xóa “$name”? Chỉ xóa được khi chưa có phiếu nhập/bán liên quan và không còn công nợ.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (approved != true || !mounted || !sameSession) return;
    setState(() => busy = true);
    try {
      await FamilyApi.deleteMasterItem(kind, id);
      message('Đã xóa “$name”.');
    } catch (e) {
      final detail = e.toString().replaceFirst('Bad state: ', '');
      message('Chưa xóa được: $detail');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _callableHelp(Object error, String prefix) {
    final text = error.toString();
    if (text.contains('permission-denied') ||
        text.contains('PERMISSION_DENIED')) {
      return '$prefix: tài khoản chưa được cấp quyền vào hộ gia đình trong Firebase. Kiểm tra thành viên hộ và đăng nhập lại.';
    }
    return '$prefix: $text';
  }

  @override
  Widget build(BuildContext context) {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null || !sameSession) {
      return const Scaffold(
          body: Center(
              child:
                  Text('Đăng nhập tài khoản gia đình để quản lý danh mục.')));
    }
    final kind = kinds[tab];
    return Scaffold(
      appBar: AppBar(title: Text(widget.partnersOnly?'Khách hàng & nhà cung cấp':'Danh mục & đối tác')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: busy ? null : (tab == 0 ? addProduct : addParty),
        icon: Icon(tab == 0
            ? Icons.set_meal_outlined
            : Icons.person_add_alt_1_outlined),
        label: Text(tab == 0
            ? 'Thêm hải sản'
            : tab == 1
                ? 'Thêm khách'
                : 'Thêm nhà cung cấp'),
      ),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SegmentedButton<int>(
              segments: [
                for (var i = widget.partnersOnly?1:0; i < labels.length; i++)
                  ButtonSegment(value: i, label: Text(labels[i]))
              ],
              selected: {tab},
              onSelectionChanged: busy ? null : (value) => setState(() {
                tab = value.first;
                search.clear();groupFilter='';
              }),
            )),
        Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText:
                      tab == 0 ? 'Tìm hải sản' : 'Tìm theo tên hoặc điện thoại',
                  border: const OutlineInputBorder()),
            )),
        if(tab==1)Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:OutlinedButton.icon(
          onPressed:busy?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CustomerGroupCatalogScreen(known:knownGroups))),
          icon:const Icon(Icons.groups_outlined),label:const Text('Quản lý / thêm nhóm khách hàng'))),
        if(tab!=0&&MediaQuery.viewInsetsOf(context).bottom==0) Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Wrap(spacing:8,runSpacing:4,children:[
          ChoiceChip(label:const Text('Tên A–Z'),selected:!debtFirst,onSelected:(_)=>setState(()=>debtFirst=false)),
          ChoiceChip(label:const Text('Nợ cao trước'),selected:debtFirst,onSelected:(_)=>setState(()=>debtFirst=true)),
          TextButton.icon(icon:const Icon(Icons.contacts_outlined),label:const Text('Thêm từ danh bạ'),onPressed:busy?null:_addFromContact),
        ])),
        if (tab == 0)
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Card(
                  child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const Expanded(
                      child: Text(
                          'Nạp danh mục 81 loại hải sản Quỳnh Lưu. Mặt hàng đã có sẽ được giữ nguyên.')),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                      onPressed: busy ? null : seedCatalog,
                      child: Text(busy ? 'Đang nạp…' : 'Nạp danh mục')),
                ]),
              ))),
        Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          key:ValueKey(kind),
          stream: _stream(kind),
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                  child: Text('Không tải được danh mục: ${snapshot.error}'));
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final query=search.text.trim();
            if(tab==1)knownGroups=customerGroups([...snapshot.data!.docs.map((d)=>d.data()),if(groupFilter.isNotEmpty){'group':groupFilter}]);
            final docs=snapshot.data!.docs.where((doc){
              final row=doc.data();
              if(tab==1&&groupFilter.isNotEmpty&&customerGroup(row)!=groupFilter)return false;
              return tab==0?CustomerSearch.matches('${row['name']??''}','',query,extra:'${row['category']??''}')
                :CustomerSearch.matches('${row['name']??''}','${row['phone']??''}',query,extra:tab==1?customerGroup(row):'');
            }).toList()..sort((a,b)=>CustomerSearch.fold('${a.data()['name']??''}').compareTo(CustomerSearch.fold('${b.data()['name']??''}')));
            Widget grouped(Widget child)=>tab!=1?child:Column(children:[Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:CustomerGroupOptions(existing:knownGroups,builder:(ctx,groups,failed)=>DropdownButtonFormField<String>(value:groupFilter,isExpanded:true,decoration:const InputDecoration(labelText:'Nhóm khách'),items:[const DropdownMenuItem(value:'',child:Text('Tất cả nhóm')),for(final g in groups)DropdownMenuItem(value:g,child:Text(g))],onChanged:(v)=>setState(()=>groupFilter=v??'')))),Expanded(child:child)]);
            if(docs.isEmpty)return grouped(Center(child:Text(query.isNotEmpty||groupFilter.isNotEmpty?'Không tìm thấy kết quả.':tab==0?'Chưa có hải sản. Bấm “Nạp danh mục”.':'Chưa có đối tác. Bấm nút thêm để tạo.')));
            Widget list(Map<String,int>? balances,bool cached){
              final sorted=[...docs];
              if(debtFirst&&balances!=null)sorted.sort((a,b){
                final cmp=(balances[b.id]??-1).compareTo(balances[a.id]??-1);
                return cmp!=0?cmp:CustomerSearch.fold('${a.data()['name']??''}').compareTo(CustomerSearch.fold('${b.data()['name']??''}'));
              });
              return ListView.builder(
              padding:const EdgeInsets.fromLTRB(12,0,12,88),itemCount:docs.length,itemBuilder:(context,index){
                final doc=sorted[index],row=doc.data(),name='${row['name']??doc.id}';
                if(tab==0)return Card(child:ListTile(
                  leading:const CircleAvatar(child:Icon(Icons.set_meal_outlined)),
                  title:Text(name),subtitle:Text('${row['category']??'Khác'} · ${row['baseUnit']??'kg'}'),
                  trailing:IconButton(tooltip:'Xóa danh mục',onPressed:busy?null:()=>deleteItem(doc.id,name),icon:const Icon(Icons.delete_outline)),
                ));
                final amount=balances==null?null:cached?balances[doc.id]:balances[doc.id]??0;
                final debt=amount==null?'Chưa xác minh công nợ': '${tab==1?'Còn phải thu':'Còn phải trả'}: ${NumberFormat.decimalPattern('vi_VN').format(amount)} đ${cached?' (dữ liệu đệm)':''}';
                return Card(child:Padding(padding:const EdgeInsets.symmetric(vertical:6,horizontal:12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  ListTile(contentPadding:EdgeInsets.zero,leading:CircleAvatar(child:Icon(tab==1?Icons.person_outline:Icons.storefront_outlined)),
                    title:Text(name,style:const TextStyle(fontWeight:FontWeight.w700)),
                    subtitle:Text([if(tab==1)customerGroup(row),row['phone'],row['address']].where((v)=>v!=null&&'$v'.trim().isNotEmpty).join(' · ')),
                    trailing:PopupMenuButton<String>(tooltip:'Quản lý đối tác',enabled:!busy,onSelected:(v){
                      if(v=='edit')_partyForm(id:doc.id,existing:row);
                      if(v=='group')_assignGroup(doc.id,row);
                      if(v=='delete')deleteItem(doc.id,name);
                    },itemBuilder:(_)=>[
                      const PopupMenuItem(value:'edit',child:Text('Sửa thông tin')),
                      if(tab==1)const PopupMenuItem(value:'group',child:Text('Đổi nhóm khách')),
                      PopupMenuItem(value:'delete',child:Text('Xóa danh mục')),
                    ]),
                    onTap:busy?null:()=>_partyForm(id:doc.id,existing:row),
                  ),
                  Text(debt,style:TextStyle(fontWeight:FontWeight.w600,color:amount!=null&&amount>0?Theme.of(context).colorScheme.error:null)),
                  Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:busy?null:()=>_openPartyDebt(doc.id,row),icon:const Icon(Icons.account_balance_wallet_outlined,size:18),label:const Text('Xem công nợ'))),
                ])));
              },
            );
            }
            if(tab==0)return list(null,false);
            return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:_stream('balances'),builder:(context,b){
              final data=b.data, prefix=tab==1?'customer_':'supplier_';
              final cached=data?.metadata.isFromCache==true||data?.metadata.hasPendingWrites==true;
              final amounts=data==null||b.hasError||(cached&&data.docs.isEmpty)?null:<String,int>{
                for(final d in data.docs)if(d.id.startsWith(prefix))d.id.substring(prefix.length):(d.data()['balanceVnd'] as num?)?.toInt()??0,
              };
              return grouped(list(amounts,cached));
            });
          },
        )),
      ]),
    );
  }
}


class _PartyForm extends StatefulWidget{
  const _PartyForm({required this.customer,required this.editing,required this.initial,required this.groups});
  final bool customer,editing;
  final Map<String,String> initial;
  final List<String> groups;
  @override State<_PartyForm> createState()=>_PartyFormState();
}
class _PartyFormState extends State<_PartyForm>{
  late final Map<String,String> values=Map.of(widget.initial);
  final form=GlobalKey<FormState>();
  late final groupController=TextEditingController(text:values['group']=='Chưa phân nhóm'?'':values['group']);
  @override void dispose(){groupController.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(
    title:Text('${widget.editing?'Sửa':'Thêm'} ${widget.customer?'khách hàng':'nhà cung cấp'}'),
    content:SingleChildScrollView(child:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
      FieldCaption(label: 'Tên *', child: TextFormField(initialValue:values['name'],autofocus:true,textCapitalization:TextCapitalization.words,maxLength:120,decoration:const InputDecoration(),onChanged:(v)=>values['name']=v,validator:(v)=>v==null||v.trim().isEmpty?'Nhập tên':null)),
      FieldCaption(label: 'Các số điện thoại', child: TextFormField(initialValue:values['phone'],keyboardType:TextInputType.text,maxLength:240,decoration:const InputDecoration(helperText:'Ngăn cách bằng dấu /'),onChanged:(v)=>values['phone']=v)),
      FieldCaption(label: 'Địa chỉ (không bắt buộc)', child: TextFormField(initialValue:values['address'],textCapitalization:TextCapitalization.sentences,maxLength:300,decoration:const InputDecoration(),onChanged:(v)=>values['address']=v)),
      if(widget.customer) FieldCaption(label:'Nhóm khách hàng',child:TextFormField(controller:groupController,maxLength:60,onChanged:(v)=>values['group']=v,decoration:const InputDecoration(hintText:'Khu A, Khu B, Khu xạ trị, Ngoại viện…'))),
      if(widget.customer) CustomerGroupOptions(existing:widget.groups,builder:(ctx,groups,failed)=>Column(children:[
        Wrap(spacing:4,children:[for(final g in groups)ActionChip(label:Text(g),onPressed:()=>setState((){groupController.text=g;values['group']=g;}))]),
        TextButton.icon(onPressed:()async{final n=await showAddCustomerGroup(context,groups);if(n!=null&&mounted)setState((){groupController.text=n;values['group']=n;});},icon:const Icon(Icons.add),label:const Text('Thêm nhóm mới')),
      ])),
      if(widget.initial['work']?.isNotEmpty==true)FieldCaption(label: 'Nơi làm việc (đã lưu trước đây)', child: TextFormField(initialValue:values['work'],decoration:const InputDecoration(),onChanged:(v)=>values['work']=v)),
    ]))),
    actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Hủy')),FilledButton(onPressed:(){
      if(form.currentState?.validate()!=true)return;
      Navigator.pop(context,values.map((k,v)=>MapEntry(k,v.trim())));
    },child:const Text('Lưu'))],
  );
}
