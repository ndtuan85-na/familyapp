import 'money_input.dart';
import 'pending_order_summary.dart';
import 'pending_order_xlsx.dart';
import 'field_caption.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'cloud_sync.dart';
import 'customer_search.dart';
import 'preorder_logic.dart';
import 'customer_group_picker.dart';
import 'customer_group_catalog.dart';
import 'models.dart';
import 'pending_sync_screen.dart';
import 'sales_export.dart';
import 'sales_report.dart';
import 'customer_order_text.dart';
import 'status_style.dart';
import 'work_priority.dart';
import 'store.dart';
import 'v2_api.dart';
import 'v2_screen.dart';

typedef _Snapshot = QuerySnapshot<Map<String, dynamic>>;
const _green = Color(0xff076f62);
final _money = NumberFormat.decimalPattern('vi_VN');
String _vnd(int n) => '${_money.format(n)} đ';
String _date(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(d);
DateTime? _timestamp(dynamic x) => x is Timestamp ? x.toDate().toLocal() : x is String ? DateTime.tryParse(x)?.toLocal() : null;

class SalesDeliveryScreen extends StatefulWidget {
  const SalesDeliveryScreen({super.key, this.initialFilter = SaleFilter.pending, this.pendingOnly = false,this.initialGroup=''});
  final bool pendingOnly;
  final String initialGroup;
  final SaleFilter initialFilter;
  @override
  State<SalesDeliveryScreen> createState() => _SalesDeliveryScreenState();
}

class _SalesDeliveryScreenState extends State<SalesDeliveryScreen> {
  final sync = CloudSync.instance;
  late final owner = sync.currentUser?.uid;
  late final household = sync.householdId;
  late SaleFilter filter = widget.pendingOnly ? SaleFilter.pending : widget.initialFilter;
  SaleDateBasis basis = SaleDateBasis.scheduled;
  SaleSort sort=SaleSort.priority;
  DateTimeRange? range;
  String query = '';
  late String group=widget.initialGroup;
  bool packing = false, detail = false;
  final Map<String, String> packed = {};
  final busy = <String>{}, selected = <String>{};
  Stream<_Snapshot>? orders, customers;
  StreamSubscription<void>? localChanges;
  Timer? clock;
  Map<String, PendingOperation> localActions = {};
  bool loadingLocal = true, localError = false;
  int _localReadRevision = 0;
  bool get validSession => owner != null && household != null && sync.currentUser?.uid == owner && sync.householdId == household;

  @override
  void initState() {
    super.initState();
    // Evaluate captured session once, never switch report household silently.
    if (validSession) {
      orders = FamilyApi.collection('orders').where('kind', isEqualTo: 'sale').snapshots(includeMetadataChanges: true);
      customers = FamilyApi.collection('customers').snapshots(includeMetadataChanges: true);
      localChanges = Store.instance.changes.stream.listen((_) => _readLocal());
      _readLocal();
    }
    sync.sessionRevision.addListener(_sessionChanged);
    clock = Timer.periodic(const Duration(minutes: 1), (_) { if (mounted) setState(() {}); });
  }

  void _sessionChanged() { if (mounted) setState(() {}); }
  @override
  void dispose() {
    clock?.cancel();
    localChanges?.cancel();
    sync.sessionRevision.removeListener(_sessionChanged);
    super.dispose();
  }

  Future<void> _readLocal() async {
    if (!validSession) return;
    final revision = ++_localReadRevision;
    try {
      final pending = await Store.instance.pendingOperations(uid: owner, householdId: household);
      if (!mounted || !validSession || revision != _localReadRevision) return;
      setState(() {
        localActions = {for (final op in pending)
          if (op.type == 'confirmOrder' || op.type == 'cancelOrder') '${op.payload['orderId']}': op};
        loadingLocal = false; localError = false;
      });
    } catch (_) {
      if (mounted && validSession && revision == _localReadRevision) setState(() { loadingLocal = false; localError = true; });
    }
  }

  String _localLabel(String id) {
    if (loadingLocal || localError) return 'Chưa đọc được hàng đợi';
    final op = localActions[id];
    return op == null ? '' : op.type == 'confirmOrder' ? 'Xác nhận chờ đồng bộ' : 'Hủy chờ đồng bộ';
  }
  String _actor(String uid) => sync.personName(uid);
  void _message(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }
  void _setFilter(SaleFilter value) => setState(() { filter = value; selected.clear(); });
  void _setRange(DateTimeRange? value) => setState(() { range = value; selected.clear(); });
  Future<void> _chooseRange() async {
    final date = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100),
      initialDateRange: range ?? DateTimeRange(start: date, end: date), helpText: 'Chọn khoảng ngày');
    if (picked != null && mounted) _setRange(picked);
  }

  Future<bool> _ask(String title, String text) async =>
    await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title), content: Text(text), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Quay lại')),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Xác nhận')),
      ],
    )) ?? false;

  Future<void> _edit(SaleRow row) async {
    if(!validSession||!row.pending||busy.isNotEmpty||loadingLocal||localError||localActions.containsKey(row.id))return;
    setState(()=>busy.add(row.id));
    try{
      final pending=await Store.instance.pendingOperations(uid:owner,householdId:household);
      if(pending.any((op)=>op.payload['orderId']==row.id||op.payload['idempotencyKey']==row.id))throw StateError('Đơn có thao tác chờ đồng bộ.');
      if(!mounted||!validSession)return;
      final data=await FamilyApi.saleForEdit(row.id);
      if(!mounted||!validSession)return;
      final changed=await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>BookkeepingScreen(initialKind:'sale',editOrderId:row.id,editData:data)));
      if(mounted&&changed==true){selected.remove(row.id);_message('Đã lưu thay đổi đơn chưa giao.');}
    }catch(e){_message('Không mở được đơn để sửa: $e');}
    finally{if(mounted){setState(()=>busy.remove(row.id));await _readLocal();}}
  }

  Future<({int paid,String method,String fund})?> _deliveryPayment(SaleRow row) async {
    final due = row.unpaidAtOrder < 0 ? 0 : row.unpaidAtOrder;
    final controller = MoneyController(text: '0');
    var method = 'bank', fund = 'self';
    final result = await showDialog<({int paid,String method,String fund})>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
      final paid = int.tryParse(controller.text.replaceAll('.','')) ?? 0;
      return AlertDialog(title:const Text('Giao hàng & thu tiền'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(row.name),Text('Còn phải thu: ${_vnd(due)}'),const SizedBox(height:12),
        const Text('Số tiền thực nhận'),TextField(controller:controller,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()],onChanged:(_)=>refresh((){})),
        Wrap(spacing:8,children:[TextButton(onPressed:()=>refresh(()=>controller.text='0'),child:const Text('Chưa thu')),TextButton(onPressed:()=>refresh(()=>controller.text=moneyText(due)),child:const Text('Thu đủ'))]),
        if(paid>0)...[const Text('Hình thức'),DropdownButton<String>(isExpanded:true,value:method,items:const [DropdownMenuItem(value:'bank',child:Text('Chuyển khoản')),DropdownMenuItem(value:'cash',child:Text('Tiền mặt'))],onChanged:(v)=>refresh((){method=v!;fund='self';})),
        if(method=='bank') DropdownButton<String>(isExpanded:true,value:fund,items:[DropdownMenuItem(value:'self',child:Text('Tài khoản ${sync.personName(owner)}')),DropdownMenuItem(value:'other',child:Text('Tài khoản ${sync.partnerName}'))],onChanged:(v)=>refresh(()=>fund=v!)),
        Text('Người thu: ${sync.personName(owner)}'),
        Text('Tiền vào quỹ: ${fund=='other'?sync.partnerName:sync.personName(owner)}'),],
        Text('Còn nợ: ${_vnd(due-paid)}'),if(paid>due)const Text('Không được thu vượt số còn nợ.')
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),FilledButton(onPressed:paid>due?null:()=>Navigator.pop(ctx,(paid:paid,method:paid>0?method:'cash',fund:paid>0?fund:'self')),child:const Text('Xác nhận'))]);
    }));
    controller.dispose();return result;
  }

  Future<void> _action(List<SaleRow> rows, {required bool confirm}) async {
    if (!validSession || busy.isNotEmpty || loadingLocal || localError) return;
    final eligible = rows.where((r) => r.pending && !localActions.containsKey(r.id)).toList();
    if (eligible.isEmpty) return;
    final title = confirm
        ? (eligible.length == 1 ? 'Xác nhận đã giao hàng?' : 'Xác nhận đã giao ${eligible.length} đơn?')
        : 'Hủy đơn bán?';
    final singleOrderSummary = eligible.length == 1
        ? '${eligible.first.name} · ${_vnd(eligible.first.total)}\n\n' : '';
    final explanation = confirm
        ? '${singleOrderSummary}Chỉ xác nhận khi khách đã nhận hàng (kể cả bán tại chỗ). Tồn kho, sổ bán và công nợ được ghi đúng một lần khi máy chủ xác nhận. Nếu chưa có mạng, thao tác chờ đồng bộ.'
        : 'Chỉ hủy đơn chưa giao. Nếu đã thu ứng trước, hãy hoàn tiền khách trước khi xác nhận; ứng dụng sẽ ghi chi vào quỹ của bạn. Đơn đã giao phải dùng nghiệp vụ trả hàng.';
    final payment = confirm && eligible.length == 1 ? await _deliveryPayment(eligible.first) : null;
    if (confirm && eligible.length == 1 && payment == null) return;
    if ((!(confirm && eligible.length == 1) && !await _ask(title, confirm ? '$explanation Không thu thêm tiền khi xác nhận nhiều đơn.' : explanation)) || !mounted || !validSession || busy.isNotEmpty || localError || loadingLocal) return;
    setState(() => busy.addAll(eligible.map((r)=>r.id)));
    var done = 0, queued = 0, failed = 0;
    String? lastError;
    for (final row in eligible) {
      if (!validSession) break;
      try {
        final synced = await sync.queueOrderAction(confirm ? 'confirmOrder' : 'cancelOrder', row.id,deliveryPaidVnd:payment?.paid??0,deliveryMethod:payment?.method??'cash',deliveryFund:payment?.fund??'self',expectedRevision:(row.data['revision'] as num?)?.toInt()??0);
        if (synced) { done++; } else { queued++; }
      } catch(e) { failed++; lastError = '$e'; }
    }
    if (!mounted) return;
    setState(() { busy.clear(); selected.clear(); });
    await _readLocal();
    _message([
      if (done > 0) '${confirm ? 'Đã giao' : 'Đã hủy'} $done đơn trên máy chủ',
      if (queued > 0) '$queued thao tác đang chờ đồng bộ; chưa đổi trạng thái máy chủ',
      if (failed > 0) '$failed đơn cần kiểm tra: $lastError',
    ].join(' · '));
  }

  Future<void> _export(List<SaleRow> rows, DateTime now, bool cached) async {
    if (!validSession || rows.isEmpty) return;
    // Build exactly the displayed filtered list; never re-query an unfiltered set.
    final data = salesCsv(rows, now, _date, cached: cached, actorLabel: _actor, localActionLabel: _localLabel);
    final filename = 'TamAn_don_ban_${filter.name}_${DateFormat('yyyyMMdd_HHmmss').format(now)}.csv';
    try {
      await exportSalesCsv(filename, data);
      if (mounted) _message('Đã gửi file CSV để tải/chia sẻ. Trên iPhone, kiểm tra Tệp hoặc bảng chia sẻ.');
    } catch (e) {
      if (mounted) _message('Chưa xuất được file: $e');
    }
  }

  Future<void> _exportPending(List<PendingCustomerSummary> groups, DateTime now, bool cached) async {
    if (!validSession || groups.isEmpty) return;
    try {
      final bytes = pendingOrdersXlsx(groups, cached: cached, localLabel: _localLabel);
      await exportPendingXlsx('TamAn_don_chua_giao_${DateFormat('yyyyMMdd_HHmmss').format(now)}.xlsx', bytes);
      _message('Đã gửi file Excel để tải/chia sẻ. Trên iPhone, kiểm tra ứng dụng Tệp.');
    } catch (e) {
      _message('Chưa xuất được file Excel: $e');
    }
  }

  Future<void> _exportGrouped(List<SaleRow> rows,DateTime now,bool cached) async {
    if(!validSession||rows.isEmpty)return;
    try {
      await exportPendingXlsx('TamAn_don_ban_theo_nhom_${DateFormat('yyyyMMdd_HHmmss').format(now)}.xlsx',groupedSalesXlsx(rows,now,cached:cached,localLabel:_localLabel));
      if(mounted)_message('Đã xuất Excel theo nhóm.');
    }catch(e){if(mounted)_message('Chưa xuất được Excel: $e');}
  }
  Future<void> _copyGrouped(List<PendingCustomerSummary> groups,bool cached) async {
    if(!validSession||groups.isEmpty)return;
    try{await Clipboard.setData(ClipboardData(text:groupedPendingText(groups,cached:cached,localLabel:_localLabel)));if(mounted)_message('Đã sao chép theo nhóm để gửi Zalo.');}
    catch(_){if(mounted)_message('Không sao chép được danh sách.');}
  }

  Future<void> _copyCustomerOrder(SaleRow row,bool cached) async {
    if(!validSession)return;
    try{
      final text=customerOrderText(row);
      await Clipboard.setData(ClipboardData(text:text));
      if(mounted)_message(cached?'Đã sao chép. Dữ liệu đệm, kiểm tra lại trước khi gửi khách.':'Đã sao chép đơn và tổng tiền để gửi khách.');
    }on StateError catch(e){if(mounted)_message(e.message.toString());}
    catch(_){if(mounted)_message('Không sao chép được đơn hàng.');}
  }

  @override
  Widget build(BuildContext context) {
    if (!validSession || orders == null || customers == null) {
      return Scaffold(appBar: AppBar(title: const Text('Đơn bán & giao hàng')),
        body: const Center(child: Text('Đăng nhập lại tài khoản gia đình để xem đơn.')));
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.pendingOnly ? 'Đơn chưa giao' : 'Đơn bán & giao hàng'), actions: [
        if (!widget.pendingOnly) IconButton(tooltip: 'Xem đơn chưa giao', icon: const Icon(Icons.list_alt),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SalesDeliveryScreen(pendingOnly: true,initialGroup:group)))),
        IconButton(tooltip: 'Phiếu chờ đồng bộ', icon: const Icon(Icons.cloud_upload_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PendingSyncScreen()))),
      ]),
      body: SafeArea(top: false, child: StreamBuilder<_Snapshot>(stream: orders, builder: (context, os) {
        if (os.hasError) return Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Không tải được đơn bán: ${os.error}')));
        if (!os.hasData) return const Center(child: CircularProgressIndicator());
        final od = os.data!;
        return StreamBuilder<_Snapshot>(stream: customers, builder: (context, cs) {
          final cd = cs.data;
          final contacts = <String, Map<String,dynamic>>{for (final d in cd?.docs ?? <QueryDocumentSnapshot<Map<String,dynamic>>>[]) d.id:d.data()};
          final cached = od.metadata.isFromCache || od.metadata.hasPendingWrites || cd == null || cd.metadata.isFromCache || cd.metadata.hasPendingWrites || cs.hasError;
          final unknown = od.metadata.isFromCache && od.docs.isEmpty;
          final now = DateTime.now();
          final all = od.docs.map((doc) {
            final row=doc.data();
            return SaleRow(doc.id,row,contacts['${row['counterpartyId']}'] ?? const <String,dynamic>{},_timestamp);
          }).toList();
          final availableGroups=customerGroups([...contacts.values,...all.map((r)=>{'group':r.group}),if(group.isNotEmpty){'group':group}]);
          final activeGroup=availableGroups.contains(group)?group:'';
          final byRange = all.where((row) => (activeGroup.isEmpty||row.group==activeGroup) && row.inRange(basis,range?.start,range?.end)
            && (CustomerSearch.matches(row.name,row.phone,query) || (query.trim().isNotEmpty && CustomerSearch.matches(row.items,'',query)))).toList();
          final ordered = byRange.where((row)=>row.matches(filter,now)).toList()
            ..sort((a,b)=>compareSaleRows(a,b,now,sort));
          final byGroup=groupedSaleRows(ordered);
          final rows=byGroup.values.expand((r)=>r).toList();
          final includedSelected = rows.where((r)=>selected.contains(r.id) && r.pending && !localActions.containsKey(r.id)).toList();
          final groups = pendingSummaries(rows);
          final total=rows.fold<int>(0,(sum,r)=>sum+r.total);
          final today=DateUtils.dateOnly(now);
          String count(SaleFilter f)=>unknown ? '—' : '${byRange.where((r)=>r.matches(f,now)).length}';
          return ListView(
            padding: const EdgeInsets.fromLTRB(12,8,12,24),
            children: [
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8,runSpacing: 6,children: [
                  for(final f in (widget.pendingOnly ? [SaleFilter.pending] : [SaleFilter.overdue,SaleFilter.pending,SaleFilter.delivered,SaleFilter.all,SaleFilter.cancelled]))
                    ChoiceChip(avatar:Icon(f==SaleFilter.overdue?Icons.warning_amber_rounded:f==SaleFilter.pending?Icons.local_shipping_outlined:f==SaleFilter.delivered?Icons.check_circle_outline:f==SaleFilter.cancelled?Icons.cancel_outlined:Icons.list_alt,size:17),
                      label: Text('${saleFilterLabel(f)} · ${count(f)}'), selected: filter==f,
                      selectedColor:StatusPill.colors(f==SaleFilter.overdue?StatusTone.urgent:f==SaleFilter.delivered?StatusTone.success:StatusTone.info).$1,
                      onSelected: (_) => _setFilter(f)),
                ]),
                const SizedBox(height: 10),
                TextField(onChanged:(v)=>setState((){query=v;selected.clear();}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText:'Tên, số điện thoại, mặt hàng')),
                const SizedBox(height:8),
                FieldCaption(label:'Lọc theo nhóm / khu giao hàng',child:CustomerGroupOptions(existing:availableGroups,builder:(ctx,allGroups,failed)=>DropdownButtonFormField<String>(key:ValueKey(activeGroup),value:activeGroup,isExpanded:true,items:[const DropdownMenuItem(value:'',child:Text('Tất cả nhóm')),for(final g in allGroups)DropdownMenuItem(value:g,child:Text(g))],onChanged:(v)=>setState((){group=v??'';selected.clear();packed.clear();})))),
                FieldCaption(label: 'Sắp xếp', child: DropdownButtonFormField<SaleSort>(value:sort,isExpanded:true,decoration:const InputDecoration(prefixIcon:Icon(Icons.sort)),items:const [
                  DropdownMenuItem(value:SaleSort.priority,child:Text('Ưu tiên giao hàng')),
                  DropdownMenuItem(value:SaleSort.newest,child:Text('Đơn mới nhất')),
                  DropdownMenuItem(value:SaleSort.value,child:Text('Giá trị cao nhất')),
                ],onChanged:(v){if(v!=null)setState(()=>sort=v);})),
                const SizedBox(height: 10),
                Wrap(spacing: 6,runSpacing: 4,children: [
                  ChoiceChip(label:const Text('Mọi ngày'),selected:range==null,onSelected:(_)=>_setRange(null)),
                  ChoiceChip(label:const Text('Hôm nay'),selected:range!=null && DateUtils.isSameDay(range!.start,today)&&DateUtils.isSameDay(range!.end,today),
                    onSelected:(_){setState(()=>basis=SaleDateBasis.scheduled);_setRange(DateTimeRange(start:today,end:today));}),
                  ActionChip(avatar:const Icon(Icons.date_range,size:18),label:Text(range==null?'Khoảng ngày':'${DateFormat('dd/MM').format(range!.start)} – ${DateFormat('dd/MM').format(range!.end)}'),onPressed:_chooseRange),
                ]),
                if(range!=null) Padding(padding:const EdgeInsets.only(top:8),child:FieldCaption(label: 'Lọc theo', child: DropdownButtonFormField<SaleDateBasis>(
                  value:basis, isExpanded:true, decoration:const InputDecoration(),
                  items: [
                    const DropdownMenuItem(value:SaleDateBasis.scheduled,child:Text('Ngày hẹn giao')),
                    const DropdownMenuItem(value:SaleDateBasis.created,child:Text('Ngày lập đơn')),
                    if (!widget.pendingOnly) const DropdownMenuItem(value:SaleDateBasis.confirmed,child:Text('Ngày xác nhận giao')),
                  ], onChanged:(v){if(v!=null)setState((){basis=v;selected.clear();});},
                ))),
              ]))),
              if(cached) const Card(color:Color(0xfffff3e4),child:ListTile(
                leading:Icon(Icons.cloud_off_outlined), title:Text('Dữ liệu có thể chưa mới nhất'),
                subtitle:Text('Báo cáo sử dụng bản đệm hoặc danh bạ chưa tải xong. Các thao tác chưa gửi chỉ có trên thiết bị này.'),
              )),
              if(localError) const Text('Chưa đọc được hàng đợi trên thiết bị. Không thể xác định thao tác đang chờ gửi.'),
              Card(color:const Color(0xffe5f1ed),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text('${saleFilterLabel(filter)} · ${unknown?'—':rows.length} đơn',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17,color:_green)),
                const SizedBox(height:5),
                Text('Tổng thành tiền đơn: ${unknown?'—':_vnd(total)}',style:const TextStyle(fontWeight:FontWeight.w700)),
                const Text('Tổng giá trị đơn theo bộ lọc, không phải số tiền đã thu hay công nợ hiện tại.',style:TextStyle(fontSize:12)),
                const SizedBox(height:8),
                if (widget.pendingOnly) ...[
                  Text('${unknown?'—':groups.length} khách hàng · ${byGroup.length} nhóm',style:const TextStyle(fontWeight:FontWeight.w700)),
                  const SizedBox(height:8),
                  FilledButton.icon(onPressed:unknown||groups.isEmpty?null:()=>_exportPending(groups,now,cached),icon:const Icon(Icons.file_download_outlined),label:const Text('Xuất Excel theo nhóm (.xlsx)')),
                  OutlinedButton.icon(onPressed:unknown||rows.isEmpty?null:()=>_export(rows,now,cached),icon:const Icon(Icons.download_outlined),label:const Text('Xuất CSV chi tiết từng đơn')),
                ] else ...[
                  FilledButton.icon(onPressed:unknown||rows.isEmpty?null:()=>_exportGrouped(rows,now,cached),icon:const Icon(Icons.file_download_outlined),label:const Text('Xuất Excel theo nhóm')),
                  OutlinedButton.icon(onPressed:unknown||rows.isEmpty?null:()=>_export(rows,now,cached),icon:const Icon(Icons.download_outlined),label:const Text('Xuất danh sách CSV')),
                  if(groups.isNotEmpty)TextButton.icon(onPressed:unknown?null:()=>_copyGrouped(groups,cached),icon:const Icon(Icons.copy),label:const Text('Sao chép đơn chưa giao theo nhóm')),
                  OutlinedButton.icon(onPressed:()=>Navigator.push(context, MaterialPageRoute(builder: (_) => SalesDeliveryScreen(pendingOnly: true,initialGroup:group))),icon:const Icon(Icons.list_alt),label:const Text('Xem gọn đơn chưa giao')),
                ],
              ]))),
              if(widget.pendingOnly) Wrap(spacing:8, runSpacing:4, children:[
                ChoiceChip(label:const Text('Xem gọn'),selected:!packing&&!detail,onSelected:(_)=>setState((){packing=false;detail=false;selected.clear();})),
                ChoiceChip(label:const Text('Chi tiết đơn'),selected:!packing&&detail,onSelected:(_)=>setState((){packing=false;detail=true;})),
                ChoiceChip(label:const Text('Soạn hàng'),selected:packing,onSelected:(_)=>setState((){packing=true;detail=false;selected.clear();})),
                TextButton.icon(onPressed:unknown||groups.isEmpty?null:()=>_copyGrouped(groups,cached),icon:const Icon(Icons.copy),label:const Text('Sao chép theo nhóm')),
              ]),
              if(includedSelected.isNotEmpty && !packing && (!widget.pendingOnly || detail)) Card(child:Padding(padding:const EdgeInsets.all(10),child:Wrap(spacing:8,runSpacing:8,children:[
                TextButton(onPressed:()=>setState(selected.clear),child:Text('Bỏ chọn (${includedSelected.length})')),
                FilledButton(onPressed:busy.isNotEmpty||localError||loadingLocal?null:()=>_action(includedSelected,confirm:true),child:Text('Xác nhận ${includedSelected.length} đơn đã giao')),
              ]))),
              if(unknown)
                const Card(child:ListTile(title:Text('Chưa có danh sách xác nhận từ máy chủ'),subtitle:Text('Kết nối mạng để xem đơn của cả hai thành viên.')))
              else if(rows.isEmpty) const Card(child:ListTile(title:Text('Không có đơn phù hợp')))
              else for(final entry in byGroup.entries) ...[
                _groupHeader(entry.key,entry.value),
                if(widget.pendingOnly && packing) ..._packingCards(entry.value,entry.key)
                else if(widget.pendingOnly && !detail) ...pendingSummaries(entry.value).map((g) {
                  final warning = g.warning(cached:cached,localLabel:_localLabel);
                  return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text.rich(TextSpan(children:[
                      TextSpan(text:'${g.name}: ',style:const TextStyle(fontWeight:FontWeight.w800,color:_green)),
                      TextSpan(text:g.items.isEmpty?'Chưa có thông tin hàng':g.items),
                    ]),style:const TextStyle(fontSize:16,height:1.5)),
                    if(warning.isNotEmpty) Padding(padding:const EdgeInsets.only(top:6),child:Text(warning,style:const TextStyle(color:Color(0xffa65a0b),fontSize:12))),
                    if(g.rows.first.customer.isNotEmpty) Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:cached||busy.isNotEmpty?null:()=>_changeGroup(g.rows.first,availableGroups),icon:const Icon(Icons.edit_location_alt_outlined,size:16),label:const Text('Đổi nhóm'))),
                  ])));
                })
                else if(widget.pendingOnly) ...pendingCustomers(entry.value).values.map((customerRows)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Padding(padding:const EdgeInsets.all(8),child:Text('${customerRows.first.name} · ${customerRows.length} đơn',style:const TextStyle(fontWeight:FontWeight.bold,color:_green))),
                  for(final row in customerRows) _rowCard(row,now,od.metadata.isFromCache||od.metadata.hasPendingWrites,availableGroups:availableGroups,groupCached:cached),
                ]))
                else for(final row in entry.value) _rowCard(row,now,od.metadata.isFromCache||od.metadata.hasPendingWrites,availableGroups:availableGroups,groupCached:cached),
              ],
              const SizedBox(height:6),
              const Text('Đơn cũ đã xác nhận xuất được xếp vào Đã giao theo quy trình trước đây. Đơn chưa giao không làm giảm kho cho đến khi xác nhận.',style:TextStyle(fontSize:12,color:Colors.grey)),
            ],
          );
        });
      })),
    );
  }

  Widget _groupHeader(String name,List<SaleRow> rows) => Card(color:const Color(0xffd8ebe6),child:ListTile(
    leading:const Icon(Icons.location_on_outlined,color:_green),
    title:Text(name,style:const TextStyle(fontWeight:FontWeight.w800,color:_green)),
    subtitle:Text('${rows.length} đơn · ${rows.map((r){final id=(r.data['counterpartyId']??'').toString();return id.isEmpty?r.id:id;}).toSet().length} khách · ${_vnd(rows.fold<int>(0,(sum,r)=>sum+r.total))}'),
  ));
  Future<void> _changeGroup(SaleRow row,List<String> groups) async {
    final id='${row.data['counterpartyId']??''}';
    if(id.isEmpty||row.customer.isEmpty||!validSession)return;
    final before=customerGroup(row.customer);
    final next=await pickCustomerGroup(context,current:before,options:groups,customerName:row.name);
    if(next==null||!mounted||!validSession||busy.isNotEmpty)return;
    setState(()=>busy.add('group:$id'));
    try{await FamilyApi.changeCustomerGroup(id,before,next);if(mounted){setState((){selected.clear();packed.clear();});_message('Đã đổi nhóm ${row.name}: $next');}}
    catch(e){_message('Chưa lưu được nhóm: $e');}
    finally{if(mounted)setState(()=>busy.remove('group:$id'));}
  }
  List<Widget> _packingCards(List<SaleRow> rows,String groupName) {
    final items=packingItems(rows);
    return [const Padding(padding:EdgeInsets.all(8),child:Text('Đánh dấu soạn hàng chỉ lưu trong màn hình này, không xác nhận giao hoặc thay đổi kho.')),
      for(final entry in items.entries) CheckboxListTile(
        key:ValueKey('$groupName|${entry.key}'),
        value:packed['$groupName|${entry.key}']=='${entry.value.milli}:${(entry.value.orders.toList()..sort()).join(',')}',
        onChanged:(v)=>setState((){if(v==true){packed['$groupName|${entry.key}']='${entry.value.milli}:${(entry.value.orders.toList()..sort()).join(',')}';}else{packed.remove('$groupName|${entry.key}');}}),
        title:Text(entry.value.description),
        subtitle:Text('${entry.value.orders.length} đơn'),
      )];
  }

  Widget _rowCard(SaleRow row,DateTime now,bool orderCached,{required List<String> availableGroups,required bool groupCached}) {
    final op=localActions[row.id];
    final enabled=row.pending && busy.isEmpty && op==null && !loadingLocal && !localError;
    final tone=row.overdue(now)?StatusTone.urgent:row.delivered?StatusTone.success:row.cancelled?StatusTone.neutral:StatusTone.info;
    final statusColor=StatusPill.colors(tone).$2;
    final overdue=row.overdue(now);
    final late=overdue?now.difference(row.scheduled!):Duration.zero;
    final delay=late.inDays>0?'${late.inDays} ngày':late.inHours>0?'${late.inHours} giờ':late.inMinutes>0?'${late.inMinutes} phút':'dưới 1 phút';
    return Card(key: ValueKey(row.id), clipBehavior:Clip.antiAlias,child:Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpansionTile(
          leading: row.pending ? Checkbox(value:selected.contains(row.id),onChanged:enabled?(value)=>setState((){if(value==true){selected.add(row.id);}else{selected.remove(row.id);}}):null) : Icon(row.delivered?Icons.check_circle_outline:Icons.cancel_outlined,color:statusColor),
          title:Text(row.name,style:const TextStyle(fontWeight:FontWeight.w800)),
          subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Padding(padding:const EdgeInsets.symmetric(vertical:4),child:StatusPill(row.statusLabel(now),tone,overdue?Icons.warning_amber_rounded:row.delivered?Icons.check_circle_outline:row.cancelled?Icons.cancel_outlined:Icons.schedule)),
            if(overdue)Text('Trễ $delay',style:TextStyle(color:statusColor,fontWeight:FontWeight.w700)),
            Text('Nhóm: ${row.group}',style:const TextStyle(color:_green,fontWeight:FontWeight.w600)),
            Text(row.phone.isEmpty?'Chưa có SĐT':row.phone),
            if(widget.pendingOnly) for(final line in row.lines) ...[Text('${pendingQuantity((line['quantityMilli'] as num?)?.toInt()??0)} ${line['unit']??''} ${line['productName']??line['productId']??'Mặt hàng'}'),if('${line['note']??''}'.isNotEmpty)Text('Ghi chú: ${line['note']}')],
            Text('Hẹn: ${row.scheduled==null?'Chưa rõ':_date(row.scheduled)}'),
            if(row.pending&&row.scheduled==null)const StatusPill('Chưa có giờ hẹn',StatusTone.attention,Icons.event_busy),
            if(row.delivered)Text('Đã giao: ${_date(row.confirmed)}'),
            Text(_vnd(row.total),style:const TextStyle(fontWeight:FontWeight.w800,color:_green)),
            if(op!=null && row.pending) Text(op.type=='confirmOrder'?'Đã lưu xác nhận trên máy · chờ đồng bộ':'Đã lưu yêu cầu hủy · chờ đồng bộ',style:const TextStyle(color:Color(0xffa65a0b))),
          ]),
          childrenPadding:const EdgeInsets.fromLTRB(14,4,14,12),
          children:[
            Align(alignment:Alignment.centerLeft,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              if(row.address.isNotEmpty) Text('Địa chỉ: ${row.address}'),
              Text('Nhóm: ${row.group}'),
              if(row.note.isNotEmpty) Text('Ghi chú: ${row.note}'),
              Text('Người lập: ${_actor(row.creator)} · ${_date(row.created)}'),
              if(row.data['editedBy'] is String) Text('Sửa lần cuối: ${_actor(row.data['editedBy'] as String)} · ${_date(_timestamp(row.data['editedAt']))}'),
              if(row.delivered) Text('Xác nhận: ${_actor(row.confirmer)} · ${_date(row.confirmed)}'),
              if(row.delivered && (row.data['deliveryPaidVnd'] as num? ?? 0)>0) Text('Người thu khi giao: ${_actor(row.confirmer)} · Quỹ nhận: ${row.data['deliveryFund']=='other'?(sync.personAlias(row.confirmer)=='Tuấn'?'Uyên':sync.personAlias(row.confirmer)=='Uyên'?'Tuấn':'Người còn lại'):_actor(row.confirmer)}'),
              Text('Đã thu khi lập: ${_vnd(row.paid)}'),
              Text('Còn phải thu khi lập: ${_vnd(row.unpaidAtOrder)} (không phải công nợ hiện tại)'),
              const Divider(),
              for(final line in row.lines)
                Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Text('${line['productName']??line['productId']??'Mặt hàng'} · ${pendingQuantity(line['quantityMilli'] is num ? (line['quantityMilli'] as num).toInt():0)} ${line['unit']??''} · ${_vnd(line['total'] is num ? (line['total'] as num).toInt() : 0)}${'${line['note']??''}'.isEmpty?'':' · Ghi chú: ${line['note']}'}')),
              const Divider(),
              if(row.surcharge>0)Text('Phụ thu: ${_vnd(row.surcharge)}'),
              if(row.discount>0)Text('Giảm giá: -${_vnd(row.discount)}'),
              Text('Tổng tiền: ${_vnd(row.total)}',style:const TextStyle(fontWeight:FontWeight.w800,color:_green)),

            ])),
            Wrap(spacing:8,runSpacing:8,children:[
              if(row.phone.isNotEmpty) TextButton.icon(onPressed:()async{try { await Clipboard.setData(ClipboardData(text:row.phone));_message('Đã sao chép số điện thoại'); } catch (_) { _message('Không sao chép được số điện thoại.'); }},icon:const Icon(Icons.copy,size:17),label:const Text('Số điện thoại')),
              if(row.pending&&row.customer.isNotEmpty) TextButton.icon(onPressed:groupCached||busy.isNotEmpty?null:()=>_changeGroup(row,availableGroups),icon:const Icon(Icons.edit_location_alt_outlined),label:const Text('Đổi nhóm khách')),
              if(row.pending)
                TextButton(onPressed:enabled?()=>_action([row],confirm:false):null,child:const Text('Hủy đơn')),
            ]),
          ],
        ),
        if(row.pending||row.delivered)
          Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:OutlinedButton.icon(
            key:ValueKey('copy-customer-order:${row.id}'),
            onPressed:()=>_copyCustomerOrder(row,orderCached),
            icon:const Icon(Icons.copy_outlined),label:const Text('Sao chép đơn gửi khách'))),
        if (row.pending)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              OutlinedButton.icon(onPressed:enabled&&!orderCached?()=>_edit(row):null,icon:const Icon(Icons.edit_outlined),label:Text(orderCached?'Sửa đơn (cần mạng)':'Sửa đơn')),
              const SizedBox(height:6),
              FilledButton.icon(
              onPressed: enabled ? () => _action([row], confirm: true) : null,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(busy.contains(row.id) ? 'Đang xử lý…'
                  : op != null ? 'Chờ đồng bộ' : 'Xác nhận đã giao'),
            )]),
          ),
      ],
    ));
  }
}
