import 'push_bridge.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'cloud_sync.dart';
import 'v2_api.dart';
import 'sales_delivery_screen.dart';
import 'purchase_edit_screen.dart';
import 'ledger_screen.dart';

String _orderMoney(dynamic value) =>
    '${NumberFormat.decimalPattern('vi_VN').format((value as num?)?.toInt() ?? 0)} đ';
DateTime? _orderTime(dynamic value) =>
    value is Timestamp ? value.toDate().toLocal() : null;

class OrderManagementScreen extends StatefulWidget {
  const OrderManagementScreen({super.key, required this.initialKind});
  final String initialKind;
  @override
  State<OrderManagementScreen> createState() => _OrderManagementScreenState();
}

class _OrderManagementScreenState extends State<OrderManagementScreen> {
  late final String kind = widget.initialKind == 'sale' ? 'sale' : 'purchase';
  String status = 'all';
  String dateMode = 'all';
  DateTime dateFrom = DateUtils.dateOnly(DateTime.now());
  DateTime dateTo = DateUtils.dateOnly(DateTime.now());
  final Set<String> busyIds = {};
  final Set<String> selectedIds = {};

  String _dateLabel(DateTime value) => DateFormat('dd/MM/yyyy').format(value);

  Future<void> _pickDate({required bool end}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: end ? dateTo : dateFrom,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      selectedIds.clear();
      final day = DateUtils.dateOnly(picked);
      if (dateMode == 'day') {
        dateFrom = day;
        dateTo = day;
      } else if (end) {
        dateTo = day.isBefore(dateFrom) ? dateFrom : day;
      } else {
        dateFrom = day;
        if (dateTo.isBefore(day)) dateTo = day;
      }
    });
  }

  Future<void> _act(String id, bool confirm) async {
    if (busyIds.contains(id)) return;
    setState(() => busyIds.add(id));
    try {
      final synced = await CloudSync.instance
          .queueOrderAction(confirm ? 'confirmOrder' : 'cancelOrder', id);
      selectedIds.remove(id);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(synced
                ? (confirm ? 'Đã xác nhận và ghi sổ.' : 'Đã hủy phiếu.')
                : 'Đã lưu thao tác trên thiết bị; sẽ đồng bộ khi có mạng.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Chưa cập nhật được phiếu: $e')));
    } finally {
      if (mounted) setState(() => busyIds.remove(id));
    }
  }

  Future<void> _confirmSelected(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> rows) async {
    final selected = rows.where((row) => selectedIds.contains(row.id)).toList()
      ..sort((a, b) => (_orderTime(a.data()['scheduledAt']) ?? DateTime(0))
          .compareTo(_orderTime(b.data()['scheduledAt']) ?? DateTime(0)));
    if (selected.isEmpty || busyIds.isNotEmpty) return;
    final ok = await _ask('Ghi sổ ${selected.length} phiếu cũ?',
        'Mỗi phiếu sẽ cập nhật riêng vào tồn kho, công nợ và sổ giao dịch. Phiếu lỗi sẽ được giữ lại để xử lý.');
    if (!ok || !mounted) return;
    setState(() => busyIds.addAll(selected.map((d) => d.id)));
    var completed = 0;
    var queued = 0;
    final failedIds = <String>{};
    for (final doc in selected) {
      try {
        final synced =
            await CloudSync.instance.queueOrderAction('confirmOrder', doc.id);
        if (synced)
          completed++;
        else
          queued++;
      } catch (e) {
        failedIds.add(doc.id);
      }
    }
    if (!mounted) return;
    setState(() {
      busyIds.removeAll(selected.map((d) => d.id));
      selectedIds.removeAll(
          selected.map((d) => d.id).where((id) => !failedIds.contains(id)));
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text([
      if (completed > 0) 'Đã đồng bộ $completed phiếu',
      if (queued > 0)
        'Đã lưu $queued phiếu trên thiết bị để đồng bộ khi có mạng',
      if (failedIds.isNotEmpty) '${failedIds.length} phiếu cần xử lý lại',
    ].join('; '))));
  }

  Future<bool> _ask(String title, String body) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: Text(title),
                content: Text(body),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Để sau')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Xác nhận'))
                ],
              )) ??
      false;

  Widget _partyTile(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> partyOrders) {
    final first = partyOrders.first.data();
    final partyName = '${first['counterpartyName'] ?? 'Đối tác'}';
    final total = partyOrders.fold<int>(0, (subtotal, doc) {
      final row = doc.data();
      return subtotal +
          ((row['grossVnd'] as num?)?.toInt() ?? 0) +
          ((row['feeVnd'] as num?)?.toInt() ?? 0) + ((row['surchargeVnd'] as num?)?.toInt() ?? 0) -
          ((row['discountVnd'] as num?)?.toInt() ?? 0);
    });
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(kind == 'sale' ? Icons.person_outline : Icons.storefront),
        title: Text(partyName,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            '${kind == 'sale' ? 'Khách hàng' : 'Nhà cung cấp'} · ${partyOrders.length} phiếu · Tổng ${_orderMoney(total)}'),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [for (final doc in partyOrders) _orderTile(doc)],
      ),
    );
  }

  Widget _orderTile(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final row = doc.data();
    final scheduled = _orderTime(row['scheduledAt']);
    final created = _orderTime(row['createdAt']) ?? scheduled;
    final lines = (row['lines'] as List?) ?? const [];
    final rowStatus = '${row['status'] ?? ''}';
    final isPending = rowStatus == 'pending';
    final total = (row['grossVnd'] as num?)?.toInt() ?? 0;
    final net = total +
        ((row['feeVnd'] as num?)?.toInt() ?? 0) + ((row['surchargeVnd'] as num?)?.toInt() ?? 0) -
        ((row['discountVnd'] as num?)?.toInt() ?? 0);
    final overdue =
        isPending && scheduled != null && scheduled.isBefore(DateTime.now());
    String dateText(DateTime? date) => date == null
        ? 'Chưa xác định'
        : DateFormat('dd/MM/yyyy HH:mm').format(date);

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ExpansionTile(
        leading: isPending
            ? Checkbox(
                value: selectedIds.contains(doc.id),
                onChanged: (value) => setState(() {
                      if (value == true) {
                        selectedIds.add(doc.id);
                      } else {
                        selectedIds.remove(doc.id);
                      }
                    }))
            : Icon(rowStatus == 'confirmed'
                ? Icons.receipt_long_outlined
                : Icons.cancel_outlined),
        title: Text(
            'Phiếu ${created == null ? 'không rõ ngày' : _dateLabel(created)}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ngày lập: ${dateText(created)}'),
            if (row['createdBy'] is String)
              Text(row['createdBy'] == CloudSync.instance.currentUser?.uid ? 'Người lập: Bạn' : 'Người lập: Thành viên khác'),
            if (rowStatus == 'confirmed') const Text('Đã nhập kho'),
            if (rowStatus == 'pending') const Text('Phiếu cũ chưa ghi sổ'),
            if ((row['revision'] as num? ?? 0)>0) Text('Đã sửa ${row['revision']} lần'),
            Text('${lines.length} mặt hàng · Tổng ${_orderMoney(net)}'),
            if (kind == 'sale')
              Text(overdue ? 'Chưa giao · Quá giờ hẹn' : 'Chưa xuất/chưa giao'),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
                '${kind == 'purchase' ? 'Ngày nhận hàng' : 'Ngày khách nhận'}: ${dateText(scheduled)}'),
          ),
          if (rowStatus == 'confirmed')
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                  '${kind == 'purchase' ? 'Ngày nhập thực tế' : 'Ngày giao thực tế'}: ${dateText(_orderTime(row['confirmedAt']))}'),
            ),
          const Divider(),
          for (final value in lines)
            if (value is Map) _lineTile(value),
          if (isPending) ...[
            const SizedBox(height: 6),
            Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
              TextButton.icon(
                onPressed: busyIds.contains(doc.id)
                    ? null
                    : () async {
                        if (await _ask('Hủy phiếu?',
                            'Phiếu chưa được ghi vào kho hay công nợ.')) {
                          _act(doc.id, false);
                        }
                      },
                icon: const Icon(Icons.close),
                label: const Text('Hủy'),
              ),
              FilledButton.icon(
                onPressed: busyIds.contains(doc.id)
                    ? null
                    : () async {
                        if (await _ask(
                          kind == 'purchase'
                              ? 'Ghi sổ phiếu nhập cũ?'
                              : 'Xác nhận đã xuất?',
                          'Sau khi xác nhận, phiếu sẽ cập nhật tồn kho, công nợ và sổ giao dịch.',
                        )) {
                          _act(doc.id, true);
                        }
                      },
                icon: Icon(kind == 'purchase'
                    ? Icons.inventory_2_outlined
                    : Icons.local_shipping_outlined),
                label: Text(busyIds.contains(doc.id)
                    ? 'Đang ghi…'
                    : kind == 'purchase'
                        ? 'Ghi sổ phiếu cũ'
                        : 'Xác nhận đã xuất'),
              ),
            ]),
          ] else if (rowStatus == 'confirmed') ...[
            Align(alignment: Alignment.centerLeft, child: Text('Đã nhập lúc ${dateText(_orderTime(row['confirmedAt']))}')),
            Wrap(spacing: 8,runSpacing: 6,children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final saved = await Navigator.push<bool>(context,MaterialPageRoute(builder:(_)=>PurchaseEditScreen(orderId:doc.id)));
                  if(saved==true&&mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Đã sửa phiếu và cập nhật tồn kho, công nợ.')));
                },
                icon: const Icon(Icons.edit_outlined),label: const Text('Sửa phiếu')),
              if(row['documentId'] is String)
                OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>LedgerScreen(focusDocumentId:row['documentId'] as String))),
                  icon:const Icon(Icons.assignment_return_outlined),label:const Text('Trả hàng NCC')),
            ]),
          ]
          else
            const Align(
                alignment: Alignment.centerLeft, child: Text('Đã hủy phiếu')),
        ],
      ),
    );
  }

  Widget _lineTile(Map line) {
    final quantityMilli = (line['quantityMilli'] as num?)?.toInt() ?? 0;
    final quantity = (quantityMilli / 1000)
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'\.0+$'), '')
        .replaceFirst(RegExp(r'(\.\d*?)0+$'), r'$1')
        .replaceFirst(RegExp(r'\.$'), '');
    final unit = '${line['unit'] ?? ''}';
    final price = (line['unitPrice'] as num?)?.toInt() ?? 0;
    final salePrice = (line['salePriceVnd'] as num?)?.toInt();
    final lineTotal = (line['total'] as num?)?.toInt() ??
        ((price * quantityMilli + 500) ~/ 1000);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.set_meal_outlined),
      title: Text('${line['productName'] ?? line['productId'] ?? 'Mặt hàng'}'),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Số lượng: $quantity${unit.isEmpty ? '' : ' $unit'}'),
            Text(
                '${kind == 'sale' ? 'Đơn giá bán' : 'Đơn giá nhập'}: ${_orderMoney(price)}${unit.isEmpty ? '' : ' / $unit'}'),
            if (kind == 'purchase' && salePrice != null)
              Text(
                  'Giá bán dự kiến: ${_orderMoney(salePrice)}${unit.isEmpty ? '' : ' / $unit'}'),
            Text('Thành tiền: ${_orderMoney(lineTotal)}',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return const Scaffold(
          body: Center(
              child: Text('Đăng nhập tài khoản gia đình để xem phiếu.')));
    }
    if (kind == 'sale') {
      return const SalesDeliveryScreen();
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Phiếu nhập')),
      body: Column(children: [
        Card(
          margin: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Lọc theo ngày lập phiếu',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 4, children: [
                ChoiceChip(
                  label: const Text('Mọi ngày'),
                  selected: dateMode == 'all',
                  onSelected: (_) => setState(() {
                    dateMode = 'all'; selectedIds.clear();
                  }),
                ),
                ChoiceChip(
                  label: const Text('Hôm nay'),
                  selected: dateMode == 'today',
                  onSelected: (_) => setState(() {
                    selectedIds.clear();
                    dateMode = 'today';
                    dateFrom = DateUtils.dateOnly(DateTime.now());
                    dateTo = dateFrom;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Một ngày'),
                  selected: dateMode == 'day',
                  onSelected: (_) => setState(() {
                    selectedIds.clear();
                    dateMode = 'day';
                    dateTo = dateFrom;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Khoảng ngày'),
                  selected: dateMode == 'range',
                  onSelected: (_) => setState(() { dateMode = 'range'; selectedIds.clear(); }),
                ),
              ]),
              if (dateMode == 'day' || dateMode == 'range')
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () => _pickDate(end: false),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(dateMode == 'range'
                        ? 'Từ ${_dateLabel(dateFrom)}'
                        : _dateLabel(dateFrom)),
                  ),
                  if (dateMode == 'range')
                    OutlinedButton.icon(
                      onPressed: () => _pickDate(end: true),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text('Đến ${_dateLabel(dateTo)}'),
                    ),
                ]),
              if (kind == 'sale')
                const Text('Chỉ hiển thị đơn chưa xuất/chưa giao cho khách.'),
            ]),
          ),
        ),
        if (kind == 'purchase')
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final item in const {'all':'Tất cả','confirmed':'Đã nhập','pending':'Phiếu cũ chưa ghi','cancelled':'Đã hủy'}.entries)
                  ChoiceChip(label: Text(item.value), selected: status == item.key,
                    onSelected: (_) => setState(() { status = item.key; selectedIds.clear(); })),
              ])),
        Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: (kind == 'sale'
                  ? FamilyApi.collection('orders')
                      .where('status', isEqualTo: 'pending')
                  : FamilyApi.collection('orders'))
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                  child: Text(
                      'Không tải được danh sách phiếu: ${snapshot.error}'));
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final start = dateFrom;
            final endExclusive = dateTo.add(const Duration(days: 1));
            final rows = snapshot.data!.docs.where((d) {
              final row = d.data();
              if (row['kind'] != kind) return false;
              final rowStatus = '${row['status'] ?? ''}';
              if (kind == 'sale' && rowStatus != 'pending') return false;
              if (kind == 'purchase' && status != 'all' && rowStatus != status)
                return false;
              if (dateMode == 'all') return true;
              // Use creation time for day/range reporting. Legacy rows without
              // createdAt fall back to their scheduled receive/delivery time.
              final when = _orderTime(row['createdAt']) ??
                  _orderTime(row['scheduledAt']);
              return when != null &&
                  !when.isBefore(start) &&
                  when.isBefore(endExclusive);
            }).toList();
            rows.sort((a, b) {
              final aTime = _orderTime(a.data()['createdAt']) ??
                  _orderTime(a.data()['scheduledAt']) ??
                  DateTime(0);
              final bTime = _orderTime(b.data()['createdAt']) ??
                  _orderTime(b.data()['scheduledAt']) ??
                  DateTime(0);
              final priority=(a.data()['status']=='pending'?0:1).compareTo(b.data()['status']=='pending'?0:1);
              if(priority!=0)return priority;
              return kind == 'sale'
                  ? (_orderTime(a.data()['scheduledAt']) ?? DateTime(0))
                      .compareTo(
                          _orderTime(b.data()['scheduledAt']) ?? DateTime(0))
                  : bTime.compareTo(aTime);
            });
            if (rows.isEmpty)
              return Center(
                  child: Text(kind == 'sale'
                      ? 'Không có đơn chưa giao trong ngày/khoảng ngày này.'
                      : 'Không có phiếu nhập phù hợp.'));
            // Group the filtered orders by customer/supplier so the first
            // screen is easy to scan; each party can then expand their orders.
            final groups =
                <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
            for (final doc in rows) {
              final row = doc.data();
              final name = '${row['counterpartyName'] ?? 'Đối tác'}';
              final key = '${row['counterpartyId'] ?? name}'.trim();
              groups.putIfAbsent(key.isEmpty ? name : key, () => []).add(doc);
            }
            final showBulk = selectedIds.isNotEmpty;
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [
                if (showBulk)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      child: Row(children: [
                        Text('Đã chọn ${selectedIds.length} phiếu cũ'),
                        const Spacer(),
                        TextButton(
                            onPressed: () => setState(selectedIds.clear),
                            child: const Text('Bỏ chọn')),
                        FilledButton.icon(
                            onPressed: busyIds.isNotEmpty
                                ? null
                                : () => _confirmSelected(rows),
                            icon: const Icon(Icons.done_all),
                            label: const Text('Ghi sổ phiếu cũ')),
                      ]),
                    ),
                  ),
                for (final partyOrders in groups.values)
                  _partyTile(partyOrders),
              ],
            );
          },
        )),
      ]),
    );
  }
}

class InboxButton extends StatelessWidget {
  const InboxButton({super.key});
  @override
  Widget build(BuildContext context) {
    final household = CloudSync.instance.householdId;
    final uid = CloudSync.instance.currentUser?.uid;
    final button = IconButton(
        tooltip: 'Thông báo gia đình',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const NotificationInboxScreen())),
        icon: const Icon(Icons.notifications_none));
    if (household == null || uid == null) return button;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FamilyApi.collection('notifications').snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.where((doc) {
              final row = doc.data();
              return row['createdBy'] != uid &&
                  !((row['readBy'] as List?) ?? const []).contains(uid);
            }).length ??
            0;
        if (snapshot.hasData) familyPushBadge(count);
        return IconButton(
            tooltip:
                count == 0 ? 'Thông báo gia đình' : '$count thông báo chưa đọc',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const NotificationInboxScreen())),
            icon: Badge(
                isLabelVisible: count > 0,
                label: Text(count > 99 ? '99+' : '$count'),
                child: const Icon(Icons.notifications_none)));
      },
    );
  }
}

class NotificationInboxScreen extends StatelessWidget {
  const NotificationInboxScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final uid = CloudSync.instance.currentUser?.uid;
    if (uid == null || CloudSync.instance.householdId == null)
      return const Scaffold(
          body: Center(child: Text('Đăng nhập để xem thông báo.')));
    return Scaffold(
        appBar: AppBar(title: const Text('Tin nhắn gia đình'), actions: [IconButton(tooltip: 'Bật thông báo điện thoại', icon: const Icon(Icons.notifications_active), onPressed: () async { try { final token = await CloudSync.instance.currentUser!.getIdToken(); final result = await enableFamilyPush(token!); if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result))); } catch(e) { if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'))); } })]),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FamilyApi.collection('notifications').orderBy('createdAt', descending: true).limit(100).snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                  child: Text('Không tải được thông báo: ${snapshot.error}'));
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final rows = [
              ...snapshot.data!.docs
            ]..sort((a, b) => (_orderTime(b.data()['createdAt']) ?? DateTime(0))
                .compareTo(_orderTime(a.data()['createdAt']) ?? DateTime(0)));
            if (rows.isEmpty)
              return const Center(child: Text('Chưa có thông báo.'));
            return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final doc = rows[i], row = doc.data();
                  final unread = row['createdBy'] != uid &&
                      !((row['readBy'] as List?) ?? const []).contains(uid);
                  final when = _orderTime(row['createdAt']);
                  return Card(
                      child: ListTile(
                          leading: CircleAvatar(
                              child: Icon(unread
                                  ? Icons.mark_email_unread_outlined
                                  : Icons.drafts_outlined)),
                          title: Text('${row['title'] ?? 'Thông báo'}',
                              style: TextStyle(
                                  fontWeight: unread
                                      ? FontWeight.w700
                                      : FontWeight.w400)),
                          subtitle: Text(
                              '${row['body'] ?? ''}${when == null ? '' : '\n${DateFormat('dd/MM/yyyy HH:mm').format(when)}'}'),
                          isThreeLine: true,
                          trailing: unread
                              ? const Icon(Icons.circle,
                                  size: 10, color: Color(0xff087f72))
                              : null,
                          onTap: unread
                              ? () async {
                                  try {
                                    await FamilyApi.markNotificationRead(
                                        doc.id);
                                  } catch (e) {
                                    if (context.mounted)
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                              SnackBar(content: Text('$e')));
                                  }
                                }
                              : null));
                });
          },
        ));
  }
}
