import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'cloud_sync.dart';
import 'customer_search.dart';
import 'models.dart';
import 'pending_sync_screen.dart';
import 'sales_export.dart';
import 'sales_report.dart';
import 'store.dart';
import 'v2_api.dart';

typedef _Snapshot = QuerySnapshot<Map<String, dynamic>>;
const _green = Color(0xff076f62);
final _money = NumberFormat.decimalPattern('vi_VN');
String _vnd(int n) => '${_money.format(n)} đ';
String _date(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(d);
DateTime? _timestamp(dynamic x) => x is Timestamp ? x.toDate().toLocal() : x is String ? DateTime.tryParse(x)?.toLocal() : null;

class SalesDeliveryScreen extends StatefulWidget {
  const SalesDeliveryScreen({super.key, this.onPurchase, this.initialFilter = SaleFilter.pending});
  final VoidCallback? onPurchase;
  final SaleFilter initialFilter;
  @override
  State<SalesDeliveryScreen> createState() => _SalesDeliveryScreenState();
}

class _SalesDeliveryScreenState extends State<SalesDeliveryScreen> {
  final sync = CloudSync.instance;
  late final owner = sync.currentUser?.uid;
  late final household = sync.householdId;
  late SaleFilter filter = widget.initialFilter;
  SaleDateBasis basis = SaleDateBasis.scheduled;
  DateTimeRange? range;
  String query = '';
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
  String _actor(String uid) => uid.isEmpty ? '—' : uid == owner ? 'Bạn' : 'Thành viên khác';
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
        : 'Chỉ hủy đơn chưa giao. Đơn đã xác nhận phải xử lý bằng nghiệp vụ trả hàng.';
    if (!await _ask(title, explanation) || !mounted || !validSession || busy.isNotEmpty || localError || loadingLocal) return;
    setState(() => busy.addAll(eligible.map((r)=>r.id)));
    var done = 0, queued = 0, failed = 0;
    String? lastError;
    for (final row in eligible) {
      if (!validSession) break;
      try {
        final synced = await sync.queueOrderAction(confirm ? 'confirmOrder' : 'cancelOrder', row.id);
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

  @override
  Widget build(BuildContext context) {
    if (!validSession || orders == null || customers == null) {
      return Scaffold(appBar: AppBar(title: const Text('Đơn bán & giao hàng')),
        body: const Center(child: Text('Đăng nhập lại tài khoản gia đình để xem đơn.')));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Đơn bán & giao hàng'), actions: [
        if (widget.onPurchase != null)
          IconButton(tooltip: 'Phiếu nhập', onPressed: busy.isEmpty ? widget.onPurchase : null, icon: const Icon(Icons.move_to_inbox_outlined)),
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
          final byRange = all.where((row) => row.inRange(basis,range?.start,range?.end)
            && (CustomerSearch.matches(row.name,row.phone,query) || (query.trim().isNotEmpty && CustomerSearch.fold(row.items).contains(CustomerSearch.fold(query))))).toList();
          final rows = byRange.where((row)=>row.matches(filter,now)).toList()
            ..sort((a,b) {
              if (a.pending != b.pending) return a.pending ? -1 : 1;
              if (a.pending) {
                final first = a.scheduled, second = b.scheduled;
                if(first==null) return second==null ? a.id.compareTo(b.id) : 1;
                if(second==null) return -1;
                final compare=first.compareTo(second); return compare==0 ? a.id.compareTo(b.id) : compare;
              }
              final compare=(b.confirmed ?? b.created ?? DateTime(2000)).compareTo(a.confirmed ?? a.created ?? DateTime(2000));
              return compare==0 ? a.id.compareTo(b.id) : compare;
            });
          final includedSelected = rows.where((r)=>selected.contains(r.id) && r.pending && !localActions.containsKey(r.id)).toList();
          final total=rows.fold<int>(0,(sum,r)=>sum+r.total);
          final today=DateUtils.dateOnly(now);
          String count(SaleFilter f)=>unknown ? '—' : '${byRange.where((r)=>r.matches(f,now)).length}';
          return ListView(
            padding: const EdgeInsets.fromLTRB(12,8,12,24),
            children: [
              Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8,runSpacing: 6,children: [
                  for(final f in [SaleFilter.pending,SaleFilter.delivered,SaleFilter.overdue,SaleFilter.cancelled,SaleFilter.all])
                    ChoiceChip(label: Text('${saleFilterLabel(f)} · ${count(f)}'), selected: filter==f, onSelected: (_) => _setFilter(f)),
                ]),
                const SizedBox(height: 10),
                TextField(onChanged:(v)=>setState((){query=v;selected.clear();}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText:'Tên, số điện thoại, mặt hàng')),
                const SizedBox(height: 10),
                Wrap(spacing: 6,runSpacing: 4,children: [
                  ChoiceChip(label:const Text('Mọi ngày'),selected:range==null,onSelected:(_)=>_setRange(null)),
                  ChoiceChip(label:const Text('Hôm nay'),selected:range!=null && DateUtils.isSameDay(range!.start,today)&&DateUtils.isSameDay(range!.end,today),
                    onSelected:(_)=>_setRange(DateTimeRange(start:today,end:today))),
                  ActionChip(avatar:const Icon(Icons.date_range,size:18),label:Text(range==null?'Khoảng ngày':'${DateFormat('dd/MM').format(range!.start)} – ${DateFormat('dd/MM').format(range!.end)}'),onPressed:_chooseRange),
                ]),
                if(range!=null) Padding(padding:const EdgeInsets.only(top:8),child:DropdownButtonFormField<SaleDateBasis>(
                  value:basis, isExpanded:true, decoration:const InputDecoration(labelText:'Lọc theo'),
                  items:const [
                    DropdownMenuItem(value:SaleDateBasis.scheduled,child:Text('Ngày hẹn giao')),
                    DropdownMenuItem(value:SaleDateBasis.created,child:Text('Ngày lập đơn')),
                    DropdownMenuItem(value:SaleDateBasis.confirmed,child:Text('Ngày xác nhận giao')),
                  ], onChanged:(v){if(v!=null)setState((){basis=v;selected.clear();});},
                )),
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
                FilledButton.icon(onPressed:unknown||rows.isEmpty?null:()=>_export(rows,now,cached),icon:const Icon(Icons.download_outlined),label:const Text('Xuất danh sách CSV')),
              ]))),
              if(includedSelected.isNotEmpty) Card(child:Padding(padding:const EdgeInsets.all(10),child:Wrap(spacing:8,runSpacing:8,children:[
                TextButton(onPressed:()=>setState(selected.clear),child:Text('Bỏ chọn (${includedSelected.length})')),
                FilledButton(onPressed:busy.isNotEmpty||localError||loadingLocal?null:()=>_action(includedSelected,confirm:true),child:Text('Xác nhận ${includedSelected.length} đơn đã giao')),
              ]))),
              if(unknown)
                const Card(child:ListTile(title:Text('Chưa có danh sách xác nhận từ máy chủ'),subtitle:Text('Kết nối mạng để xem đơn của cả hai thành viên.')))
              else if(rows.isEmpty) const Card(child:ListTile(title:Text('Không có đơn phù hợp')))
              else for(final row in rows) _rowCard(row,now),
              const SizedBox(height:6),
              const Text('Đơn cũ đã xác nhận xuất được xếp vào Đã giao theo quy trình trước đây. Đơn chưa giao không làm giảm kho cho đến khi xác nhận.',style:TextStyle(fontSize:12,color:Colors.grey)),
            ],
          );
        });
      })),
    );
  }

  Widget _rowCard(SaleRow row,DateTime now) {
    final op=localActions[row.id];
    final enabled=row.pending && busy.isEmpty && op==null && !loadingLocal && !localError;
    final statusColor=row.overdue(now)?const Color(0xffa65a0b):row.delivered?_green:row.cancelled?Colors.grey:const Color(0xff2872a7);
    return Card(key: ValueKey(row.id), clipBehavior:Clip.antiAlias,child:Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExpansionTile(
          leading: row.pending ? Checkbox(value:selected.contains(row.id),onChanged:enabled?(value)=>setState((){if(value==true){selected.add(row.id);}else{selected.remove(row.id);}}):null) : Icon(row.delivered?Icons.check_circle_outline:Icons.cancel_outlined,color:statusColor),
          title:Text(row.name,style:const TextStyle(fontWeight:FontWeight.w800)),
          subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(row.statusLabel(now),style:TextStyle(color:statusColor,fontWeight:FontWeight.w700)),
            Text(row.phone.isEmpty?'Chưa có SĐT':row.phone),
            Text('Hẹn: ${row.scheduled==null?'Chưa rõ':_date(row.scheduled)}'),
            Text(_vnd(row.total),style:const TextStyle(fontWeight:FontWeight.w800,color:_green)),
            if(op!=null && row.pending) Text(op.type=='confirmOrder'?'Đã lưu xác nhận trên máy · chờ đồng bộ':'Đã lưu yêu cầu hủy · chờ đồng bộ',style:const TextStyle(color:Color(0xffa65a0b))),
          ]),
          childrenPadding:const EdgeInsets.fromLTRB(14,4,14,12),
          children:[
            Align(alignment:Alignment.centerLeft,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              if(row.address.isNotEmpty) Text('Địa chỉ: ${row.address}'),
              if(row.note.isNotEmpty) Text('Ghi chú: ${row.note}'),
              Text('Người lập: ${_actor(row.creator)} · ${_date(row.created)}'),
              if(row.delivered) Text('Xác nhận: ${_actor(row.confirmer)} · ${_date(row.confirmed)}'),
              Text('Đã thu khi lập: ${_vnd(row.paid)}'),
              Text('Còn phải thu khi lập: ${_vnd(row.unpaidAtOrder)} (không phải công nợ hiện tại)'),
              const Divider(),
              for(final line in row.lines)
                Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Text('${line['productName']??line['productId']??'Mặt hàng'} · ${(line['quantityMilli'] is num ? line['quantityMilli'] as num : 0)/1000} ${line['unit']??''} · ${_vnd(line['total'] is num ? (line['total'] as num).toInt() : 0)}')),
            ])),
            Wrap(spacing:8,runSpacing:8,children:[
              if(row.phone.isNotEmpty) TextButton.icon(onPressed:()async{try { await Clipboard.setData(ClipboardData(text:row.phone));_message('Đã sao chép số điện thoại'); } catch (_) { _message('Không sao chép được số điện thoại.'); }},icon:const Icon(Icons.copy,size:17),label:const Text('Số điện thoại')),
              if(row.pending)
                TextButton(onPressed:enabled?()=>_action([row],confirm:false):null,child:const Text('Hủy đơn')),
            ]),
          ],
        ),
        if (row.pending)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: FilledButton.icon(
              onPressed: enabled ? () => _action([row], confirm: true) : null,
              icon: const Icon(Icons.check_circle_outline),
              label: Text(busy.contains(row.id) ? 'Đang xử lý…'
                  : op != null ? 'Chờ đồng bộ' : 'Xác nhận đã giao'),
            ),
          ),
      ],
    ));
  }
}
