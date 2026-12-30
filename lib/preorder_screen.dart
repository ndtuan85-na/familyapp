import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'preorder_api.dart';
import 'preorder_logic.dart';
import 'v2_api.dart';
import 'cloud_sync.dart';
import 'customer_search.dart';
import 'order_amount.dart';
import 'pending_order_summary.dart';
import 'pending_order_xlsx.dart';
import 'sales_export.dart';

typedef Rows = Map<String, Map<String, dynamic>>;
typedef Snap = QuerySnapshot<Map<String, dynamic>>;
Rows _rows(Snap? s) => {
  for (final d in s?.docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[])
    d.id: d.data(),
};
String _money(int n) => '${NumberFormat.decimalPattern('vi_VN').format(n)} đ';
String _describe(Map l) =>
    '${pendingQuantity(preorderInt(l['quantityMilli']))} ${l['unit']} ${l['productName']}${'${l['note'] ?? ''}'.isEmpty ? '' : ' (${l['note']})'}';

class PreorderScreen extends StatefulWidget {
  const PreorderScreen({super.key});
  @override
  State<PreorderScreen> createState() => _PreorderScreenState();
}

class _PreorderScreenState extends State<PreorderScreen> {
  late final h = FamilyApi.household, a = FamilyApi.uid;
  late final streams = [
    for (final c in ['preorders', 'customers', 'products', 'stock'])
      FamilyApi.collection(c).snapshots(includeMetadataChanges: true),
  ];
  String group = '', query = '';
  bool history = false, busy = false;
  bool get valid =>
      mounted &&
      CloudSync.instance.householdId == h &&
      CloudSync.instance.currentUser?.uid == a;
  void say(String s) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted)
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Chưa xử lý được'),
            content: SingleChildScrollView(child: Text('$e')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(
    Rows customers,
    Rows products, {
    String? id,
    Map<String, dynamic>? row,
  }) async {
    final key = id ?? PreorderApi.newId();
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _PreorderEditor(
          customers: customers,
          products: products,
          initial: row,
          onSave: (data) async {
            if (!valid) throw StateError('Phiên đã thay đổi.');
            await PreorderApi.save(key, preorderInt(row?['revision']), data);
          },
        ),
      ),
    );
    if (result == true && valid) say('Đã lưu đặt hàng trước.');
  }

  Future<void> convert(
    String id,
    Map<String, dynamic> row,
    Rows products,
    Rows stocks,
  ) async {
    final result =
        await showDialog<
          ({
            List<int> quantities,
            bool wholesale,
            List<Map<String, dynamic>> priced,
          })
        >(
          context: context,
          builder: (_) =>
              _ConvertDialog(row: row, products: products, stocks: stocks),
        );
    if (result == null || !valid) return;
    await run(() async {
      await PreorderApi.convert(
        id,
        preorderInt(row['revision']),
        result.quantities,
        result.wholesale,
        result.priced,
      );
      say('Đã chuyển sang đơn bán chưa giao.');
    });
  }

  Future<void> batch(
    List<MapEntry<String, Map<String, dynamic>>> rows,
    Rows products,
    Rows stocks,
  ) async {
    final preview = <String, List<Map<String, dynamic>>>{}, errors = <String>[];
    // Simulate FIFO allocation, including all same-product lines.
    final virtual = {
      for (final e in stocks.entries) e.key: {...e.value},
    };
    for (final e in rows) {
      final l = preorderLines(e.value), name = '${e.value['counterpartyName']}';
      final issues = preorderShortages(name, l, virtual);
      if (issues.isNotEmpty) {
        errors.addAll(issues.map((x) => x.toString()));
        continue;
      }
      try {
        preview[e.key] = pricedPreorderLines(l, products, false);
      } catch (err) {
        errors.add('$name: $err');
        continue;
      }
      for (final d in preorderDemand(l).entries) {
        final s = virtual[d.key]!,
            holds = Map<String, dynamic>.from(s['holds'] as Map? ?? {});
        holds['preview_${e.key}'] = d.value;
        s['holds'] = holds;
      }
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chốt các đơn đủ hàng (giá lẻ)'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${preview.length} / ${rows.length} đơn đủ hàng, theo thứ tự đặt trước.',
              ),
              for (final e in rows.where(
                (e) => preview.containsKey(e.key),
              )) ...[
                Text(
                  '${e.value['counterpartyName']}: ${_money(preview[e.key]!.fold<int>(0, (a, l) => a + preorderInt(l['total'])))}',
                ),
                for (final l in preview[e.key]!)
                  Text(
                    '  ${_describe(l)} · ${_money(preorderInt(l['unitPrice']))}/${l['unit']}',
                  ),
              ],
              if (errors.isNotEmpty) ...[
                const Divider(),
                const Text(
                  'Đơn giữ lại vì thiếu hàng / chưa có giá',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final err in errors)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      err,
                      style: const TextStyle(color: Colors.deepOrange),
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: preview.isEmpty ? null : () => Navigator.pop(ctx, true),
            child: const Text('Chốt đơn đủ hàng'),
          ),
        ],
      ),
    );
    if (ok != true || !valid) return;
    await run(() async {
      var count = 0;
      final failures = <String>[];
      for (final e in rows.where((e) => preview.containsKey(e.key))) {
        if (!valid) break;
        try {
          await PreorderApi.convert(
            e.key,
            preorderInt(e.value['revision']),
            preorderLines(
              e.value,
            ).map((l) => preorderInt(l['quantityMilli'])).toList(),
            false,
            preview[e.key]!,
          );
          count++;
        } catch (err) {
          failures.add('${e.value['counterpartyName']}: $err');
        }
      }
      if (mounted)
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Đã chuyển $count đơn'),
            content: SingleChildScrollView(
              child: Text(
                failures.isEmpty
                    ? 'Các đơn khác vẫn nằm trong đặt trước.'
                    : failures.join('\n\n'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
    });
  }

  Widget load(int i, List<Snap> data) {
    if (i == streams.length)
      return content(
        _rows(data[0]),
        _rows(data[1]),
        _rows(data[2]),
        _rows(data[3]),
        data.any((s) => s.metadata.isFromCache || s.metadata.hasPendingWrites),
      );
    return StreamBuilder<Snap>(
      stream: streams[i],
      builder: (ctx, s) {
        if (s.hasError)
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Không đọc được dữ liệu. Kiểm tra kết nối và quyền Firestore Spark.\n${s.error}',
              ),
            ),
          );
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return load(i + 1, [...data, s.data!]);
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đặt hàng trước')),
    body: load(0, []),
  );
  Widget content(
    Rows orders,
    Rows customers,
    Rows products,
    Rows stocks,
    bool cached,
  ) {
    final groups = customerGroups([...orders.values, ...customers.values,if(group.isNotEmpty){'group':group}]);
    String groupOf(Map row) =>
        activeCustomerGroup(customers[row['counterpartyId']],row);
    final list =
        orders.entries
            .where(
              (e) =>
                  (history
                      ? e.value['status'] != 'open'
                      : e.value['status'] == 'open') &&
                  (group.isEmpty || groupOf(e.value) == group) &&
                  CustomerSearch.matches(
                    '${e.value['counterpartyName']}',
                    '${e.value['phone'] ?? ''}',
                    query,
                    extra: preorderLines(e.value).map(_describe).join(' '),
                  ),
            )
            .toList()
          ..sort((a, b) {
            final x = a.value['createdAt'], y = b.value['createdAt'];
            return (x is Timestamp && y is Timestamp ? x.compareTo(y) : 0);
          });
    final byGroup=<String,List<MapEntry<String,Map<String,dynamic>>>>{};
    for(final e in list){(byGroup[groupOf(e.value)]??=[]).add(e);}
    final keys=byGroup.keys.toList()..sort(compareCustomerGroups);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text(
          'Gom nhu cầu trước khi nhập hàng. Chỉ giữ kho khi chốt thành đơn bán.',
          style: TextStyle(color: Colors.blueGrey),
        ),
        if (cached)
          const Card(
            child: ListTile(
              leading: Icon(Icons.wifi_off),
              title: Text('Dữ liệu chưa đồng bộ; cần mạng để lưu hoặc chốt.'),
            ),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy || cached
                  ? null
                  : () => edit(customers, products),
              icon: const Icon(Icons.add),
              label: const Text('Thêm đặt trước'),
            ),
            OutlinedButton.icon(
              onPressed: busy || cached || history || list.isEmpty
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _SupplierScreen(
                          items: supplierDemand(
                            list.map((e) => e.value),
                            stocks,
                          ),
                        ),
                      ),
                    ),
              icon: const Icon(Icons.shopping_cart_outlined),
              label: const Text('Gom hàng gửi NCC'),
            ),
            OutlinedButton.icon(
              onPressed: busy || cached || history || list.isEmpty
                  ? null
                  : () => batch(list, products, stocks),
              icon: const Icon(Icons.done_all),
              label: const Text('Chốt đơn đủ hàng'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: groups.contains(group) ? group : '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nhóm khách hàng'),
          items: [
            const DropdownMenuItem(value: '', child: Text('Tất cả nhóm')),
            for (final g in groups) DropdownMenuItem(value: g, child: Text(g)),
          ],
          onChanged: (v) => setState(() => group = v ?? ''),
        ),
        const SizedBox(height: 8),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Tìm khách / hải sản',
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Xem đơn đã chốt / hủy'),
          value: history,
          onChanged: (v) => setState(() => history = v),
        ),
        Text(
          '${list.length} đơn',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if(list.isNotEmpty) TextButton.icon(
          onPressed:() async {
            final message=keys.map((g)=>[
              '${g.toUpperCase()} — ${byGroup[g]!.length} đơn',
              for(final e in byGroup[g]!) "${e.value['counterpartyName']}: ${preorderLines(e.value).map(_describe).join('; ')}${'${e.value['note']??''}'.isEmpty?'':' — ${e.value['note']}'}"
            ].join('\n')).join('\n\n');
            await Clipboard.setData(ClipboardData(text:message));
            if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Đã sao chép đặt trước theo nhóm.')));
          },
          icon:const Icon(Icons.copy),label:const Text('Sao chép đặt trước theo nhóm')),
        for(final g in keys)...[
          Card(color:const Color(0xffd8ebe6),child:ListTile(leading:const Icon(Icons.location_on_outlined),title:Text(g,style:const TextStyle(fontWeight:FontWeight.bold)),trailing:Text('${byGroup[g]!.length} đơn'))),
        for (final e in byGroup[g]!)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${e.value['counterpartyName']} · ${groupOf(e.value)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final l in preorderLines(e.value)) Text(_describe(l)),
                  if ('${e.value['note'] ?? ''}'.isNotEmpty)
                    Text('Ghi chú: ${e.value['note']}'),
                  if (e.value['status'] == 'open') ...[
                    for (final issue in preorderShortages(
                      '${e.value['counterpartyName']}',
                      preorderLines(e.value),
                      stocks,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          issue.toString(),
                          style: const TextStyle(color: Colors.deepOrange),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: busy || cached
                              ? null
                              : () => edit(
                                  customers,
                                  products,
                                  id: e.key,
                                  row: e.value,
                                ),
                          child: const Text('Sửa'),
                        ),
                        TextButton(
                          onPressed: busy || cached
                              ? null
                              : () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text(
                                        'Hủy phần đặt còn lại?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Không'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Hủy đặt trước'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true && valid)
                                    await run(
                                      () => PreorderApi.cancel(
                                        e.key,
                                        preorderInt(e.value['revision']),
                                      ),
                                    );
                                },
                          child: const Text('Hủy'),
                        ),
                        FilledButton(
                          onPressed: busy || cached
                              ? null
                              : () => convert(e.key, e.value, products, stocks),
                          child: const Text('Chuyển đơn bán'),
                        ),
                      ],
                    ),
                  ] else
                    Text(
                      e.value['status'] == 'converted'
                          ? 'Đã chuyển thành đơn bán'
                          : 'Đã hủy',
                    ),
                  if ((e.value['convertedIds'] as List? ?? []).isNotEmpty) ...[
                    Text(
                      'Đã chuyển ${(e.value['convertedIds'] as List).length} phiếu bán',
                    ),
                    if (e.value['status'] == 'converted' &&
                        e.value['lastConvertedLines'] is List) ...[
                      const Text('Hàng của lần chốt cuối:'),
                      for (final raw in e.value['lastConvertedLines'] as List)
                        Text(_describe(Map<String, dynamic>.from(raw as Map))),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: Text('Không có đơn phù hợp.')),
          ),
      ],
    );
  }
}

class _PreorderEditor extends StatefulWidget {
  const _PreorderEditor({
    required this.customers,
    required this.products,
    this.initial,
    required this.onSave,
  });
  final Future<void> Function(Map<String, dynamic>) onSave;
  final Rows customers, products;
  final Map<String, dynamic>? initial;
  @override
  State<_PreorderEditor> createState() => _PreorderEditorState();
}

class _PreorderEditorState extends State<_PreorderEditor> {
  late String customer = '${widget.initial?['counterpartyId'] ?? ''}';
  late String group = activeCustomerGroup(widget.customers[customer],widget.initial??{});
  String? groupBefore;
  late final name = TextEditingController(
        text: '${widget.initial?['counterpartyName'] ?? ''}',
      ),
      phone = TextEditingController(text: '${widget.initial?['phone'] ?? ''}'),
      note = TextEditingController(text: '${widget.initial?['note'] ?? ''}');
  late final lines = preorderLines(widget.initial ?? {});
  String search = '';
  bool saving = false;
  String? saveError;
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> pickProduct() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ProductDialog(products: widget.products),
    );
    if (result != null && mounted) setState(() => lines.add(result));
  }

  @override
  Widget build(BuildContext context) {
    final groups = customerGroups([
      ...widget.customers.values,
      {'group': group},
    ]);
    final customers = widget.customers.entries
        .where(
          (e) =>
              e.key == customer ||
              CustomerSearch.matches(
                '${e.value['name']}',
                '${e.value['phone'] ?? ''}',
                search,
                extra: customerGroup(e.value),
              ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Phiếu đặt trước')),
      body: IgnorePointer(
        ignoring: saving,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Tìm khách đã có',
              ),
            ),
            DropdownButtonFormField<String>(
              value: customers.any((e) => e.key == customer) ? customer : '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Khách hàng'),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Khách tạm / thêm mới'),
                ),
                for (final e in customers)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(
                      '${e.value['name']} · ${customerGroup(e.value)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() {
                customer = v ?? '';
                if (customer.isNotEmpty) {
                  final c = widget.customers[customer]!;
                  name.text = '${c['name']}';
                  phone.text = '${c['phone'] ?? ''}';
                  group = customerGroup(c);groupBefore=null;
                }
              }),
            ),
            if (customer.isEmpty) ...[
              const SizedBox(height: 8),
              TextField(
                controller: name,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Tên khách tạm'),
              ),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại (nếu có)',
                ),
              ),
            ],
            const SizedBox(height:8),
              DropdownButtonFormField<String>(
                key:ValueKey('group:$customer:$group'),
                value: group,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nhóm khách'),
                items: [
                  for (final g in groups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setState(() {if(customer.isNotEmpty)groupBefore??=customerGroup(widget.customers[customer]);group=v??group;}),
              ),
              TextButton(
                onPressed: () async {
                  final n = await showDialog<String>(
                    context: context,
                    builder: (_) => const _NewGroupDialog(),
                  );
                  if (n != null && mounted) setState(() {if(customer.isNotEmpty)groupBefore??=customerGroup(widget.customers[customer]);group=n;});
                },
                child: const Text('+ Nhóm mới'),
              ),
            if(customer.isNotEmpty) const Text('Đổi nhóm sẽ cập nhật danh mục khách và các đơn chưa giao.',style:TextStyle(fontSize:12)),
            const SizedBox(height: 12),
            for (var i = 0; i < lines.length; i++)
              Card(
                child: ListTile(
                  title: Text(_describe(lines[i])),
                  onTap: () async {
                    final l = await showDialog<Map<String, dynamic>>(
                      context: context,
                      builder: (_) => _ProductDialog(
                        products: widget.products,
                        initial: lines[i],
                      ),
                    );
                    if (l != null && mounted) setState(() => lines[i] = l);
                  },
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() => lines.removeAt(i)),
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: lines.length >= 100 ? null : pickProduct,
              icon: const Icon(Icons.add),
              label: const Text('Thêm hải sản'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: note,
              maxLength: 500,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ghi chú chung (nếu có)',
              ),
            ),
            if (saveError != null)
              Text(
                saveError!,
                style: const TextStyle(color: Colors.deepOrange),
              ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty || lines.isEmpty) {
                        setState(
                          () => saveError =
                              'Nhập tên khách và ít nhất một mặt hàng.',
                        );
                        return;
                      }
                      setState(() {
                        saving = true;
                        saveError = null;
                      });
                      try {
                        await widget.onSave({
                          'counterpartyId': customer,
                          'counterpartyName': name.text.trim(),
                          'phone': phone.text.trim(),
                          'group': group,
                          if(groupBefore!=null)'groupBefore':groupBefore,
                          'note': note.text.trim(),
                          'lines': lines,
                        });
                        if (mounted) Navigator.pop(context, true);
                      } catch (e) {
                        if (mounted)
                          setState(() => saveError = 'Chưa lưu được: $e');
                      } finally {
                        if (mounted) setState(() => saving = false);
                      }
                    },
              child: Text(saving ? 'Đang lưu…' : 'Lưu đặt trước'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewGroupDialog extends StatefulWidget {
  const _NewGroupDialog();
  @override
  State<_NewGroupDialog> createState() => _NewGroupDialogState();
}

class _NewGroupDialogState extends State<_NewGroupDialog> {
  final c = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nhóm mới'),
    content: TextField(controller: c, maxLength: 60, autofocus: true),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (c.text.trim().isNotEmpty) Navigator.pop(context, c.text.trim());
        },
        child: const Text('Thêm'),
      ),
    ],
  );
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.products, this.initial});
  final Rows products;
  final Map<String, dynamic>? initial;
  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late String id = '${widget.initial?['productId'] ?? ''}', query = '';
  late final qty = TextEditingController(
        text: pendingQuantity(
          preorderInt(widget.initial?['quantityMilli'] ?? 1000),
        ),
      ),
      note = TextEditingController(text: '${widget.initial?['note'] ?? ''}');
  String? error;
  @override
  void dispose() {
    qty.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products =
        widget.products.entries
            .where(
              (e) =>
                  e.key == id ||
                  CustomerSearch.matches('${e.value['name']}', '', query),
            )
            .toList()
          ..sort(
            (a, b) => '${a.value['name']}'.compareTo('${b.value['name']}'),
          );
    return AlertDialog(
      title: const Text('Hải sản đặt trước'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                hintText: 'Tìm hải sản',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            DropdownButtonFormField<String>(
              value: widget.products.containsKey(id) ? id : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Mặt hàng'),
              items: [
                for (final e in products)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(
                      '${e.value['name']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => id = v ?? ''),
            ),
            TextField(
              controller: qty,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText:
                    'Số lượng (${widget.products[id]?['baseUnit'] ?? ''})',
                errorText: error,
              ),
            ),
            TextField(
              controller: note,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Ghi chú riêng',
                hintText: 'Ví dụ: làm sạch, cắt khúc',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            try {
              final p = widget.products[id];
              if (p == null) throw StateError('Chọn mặt hàng');
              final q = parseOrderQuantity(qty.text, 'Số lượng');
              if (q <= 0) throw StateError('Số lượng phải lớn hơn 0');
              Navigator.pop(context, {
                'productId': id,
                'productName': p['name'],
                'unit': p['baseUnit'],
                'quantityMilli': q,
                'note': note.text.trim(),
              });
            } catch (e) {
              setState(() => error = '$e');
            }
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _ConvertDialog extends StatefulWidget {
  const _ConvertDialog({
    required this.row,
    required this.products,
    required this.stocks,
  });
  final Map<String, dynamic> row;
  final Rows products, stocks;
  @override
  State<_ConvertDialog> createState() => _ConvertDialogState();
}

class _ConvertDialogState extends State<_ConvertDialog> {
  late final lines = preorderLines(widget.row),
      controllers = [
        for (final l in lines)
          TextEditingController(
            text: pendingQuantity(preorderInt(l['quantityMilli'])),
          ),
      ];
  bool wholesale = false;
  @override
  void dispose() {
    for (final c in controllers) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<int> quantities = [];
    List<Map<String, dynamic>> priced = [];
    String? invalid;
    List<PreorderShortage> issues = [];
    try {
      for (var i = 0; i < lines.length; i++) {
        final q =
            controllers[i].text.trim().isEmpty ||
                controllers[i].text.trim() == '0'
            ? 0
            : parseOrderQuantity(controllers[i].text, 'Số lượng');
        if (q < 0 || q > preorderInt(lines[i]['quantityMilli']))
          throw StateError('Số lượng không được vượt số đặt.');
        quantities.add(q);
      }
      final selected = [
        for (var i = 0; i < lines.length; i++)
          if (quantities[i] > 0) {...lines[i], 'quantityMilli': quantities[i]},
      ];
      issues = preorderShortages(
        '${widget.row['counterpartyName']}',
        selected,
        widget.stocks,
      );
      if (selected.isEmpty) throw StateError('Chọn ít nhất một mặt hàng');
      priced = pricedPreorderLines(selected, widget.products, wholesale);
    } catch (e) {
      invalid = '$e';
    }
    final partial =
        quantities.length == lines.length &&
        List.generate(
          lines.length,
          (i) => quantities[i] < preorderInt(lines[i]['quantityMilli']),
        ).any((v) => v);
    return AlertDialog(
      title: Text('Chốt đơn: ${widget.row['counterpartyName']}'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(wholesale ? 'Giá sỉ' : 'Giá lẻ (theo ngưỡng)'),
              value: wholesale,
              onChanged: (v) => setState(() => wholesale = v),
            ),
            for (var i = 0; i < lines.length; i++) ...[
              Text(
                _describe(lines[i]),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              TextField(
                controller: controllers[i],
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Chuyển số lượng (${lines[i]['unit']})',
                ),
              ),
              const SizedBox(height: 8),
            ],
            for (final e in issues)
              Text(
                e.toString(),
                style: const TextStyle(
                  color: Colors.deepOrange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (invalid != null)
              Text(invalid, style: const TextStyle(color: Colors.deepOrange)),
            for (final l in priced)
              Text(
                '${l['productName']}: ${_money(preorderInt(l['unitPrice']))}/${l['unit']} · ${_money(preorderInt(l['total']))}',
              ),
            Text(
              'Tổng: ${_money(priced.fold<int>(0, (a, l) => a + preorderInt(l['total'])))}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (partial)
              const Text(
                'Phần chưa chuyển tiếp tục ở danh sách đặt trước.',
                style: TextStyle(color: Colors.deepOrange),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          onPressed: invalid != null || issues.isNotEmpty
              ? null
              : () => Navigator.pop(context, (
                  quantities: quantities,
                  wholesale: wholesale,
                  priced: priced,
                )),
          child: Text(partial ? 'Chốt một phần' : 'Chốt đủ'),
        ),
      ],
    );
  }
}

Future<Uint8List> supplierPng(String content) async {
  const width = 900.0;
  final painter = TextPainter(
    text: TextSpan(
      text: content,
      style: const TextStyle(
        color: Color(0xff193b36),
        fontSize: 26,
        height: 1.45,
      ),
    ),
    textDirection: ui.TextDirection.ltr,
  )..layout(maxWidth: width - 64);
  final height = (painter.height + 80).ceil();
  if (height > 10000) {
    painter.dispose();
    throw StateError('Danh sách dài, chọn ít mặt hàng hơn hoặc xuất Excel.');
  }
  final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width, height.toDouble()),
    Paint()..color = Colors.white,
  );
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, width, 10),
    Paint()..color = const Color(0xff08766c),
  );
  painter.paint(canvas, const Offset(32, 32));
  painter.dispose();
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width.toInt(), height);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('Không tạo được ảnh.');
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class _SupplierScreen extends StatefulWidget {
  const _SupplierScreen({required this.items});
  final List<SupplierDemand> items;
  @override
  State<_SupplierScreen> createState() => _SupplierScreenState();
}

class _SupplierScreenState extends State<_SupplierScreen> {
  late final chosen = {for (final item in widget.items) item.id};
  bool shortageOnly = true;
  String get message => [
    'DANH SÁCH NHỜ CHUẨN BỊ HÀNG',
    for (final x in visible)
      '${x.name}: ${pendingQuantity(shortageOnly ? x.shortage : x.requested)} ${x.unit}${x.notes.keys.any((n) => n.isNotEmpty) ? ' | Tổng nhu cầu theo cách sơ chế: ${x.noteText}' : ''}',
  ].join('\n');
  List<SupplierDemand> get visible => widget.items
      .where((x) => chosen.contains(x.id) && (!shortageOnly || x.shortage > 0))
      .toList();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gom hàng gửi nhà cung cấp')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          title: const Text('Chỉ lượng cần nhập thêm'),
          subtitle: const Text(
            'Nhu cầu theo bộ lọc trừ tồn có thể bán chung. Nên gom tất cả nhóm trước khi đặt NCC; ghi chú sơ chế là nhu cầu tổng.',
          ),
          value: shortageOnly,
          onChanged: (v) => setState(() => shortageOnly = v),
        ),
        for (final x in widget.items)
          CheckboxListTile(
            value: chosen.contains(x.id),
            onChanged: (v) => setState(
              () => v == true ? chosen.add(x.id) : chosen.remove(x.id),
            ),
            title: Text(x.name),
            subtitle: Text(
              'Cần ${pendingQuantity(x.requested)} ${x.unit} · Còn bán ${pendingQuantity(x.available)} · Thiếu ${pendingQuantity(x.shortage)}\n${x.noteText}',
            ),
          ),
        SelectableText(message),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: visible.isEmpty
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: message));
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Đã sao chép, mở Zalo để gửi NCC.'),
                      ),
                    );
                },
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép gửi Zalo'),
        ),
        OutlinedButton.icon(
          onPressed: visible.isEmpty
              ? null
              : () async {
                  try {
                    await exportPriceFile(
                      'TamAn_gom_hang.xlsx',
                      supplierDemandXlsx(visible, shortageOnly: shortageOnly),
                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                    );
                  } catch (e) {
                    if (context.mounted)
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
          icon: const Icon(Icons.table_view),
          label: const Text('Xuất Excel'),
        ),
        OutlinedButton.icon(
          onPressed: visible.isEmpty
              ? null
              : () async {
                  try {
                    await exportPriceFile(
                      'TamAn_gom_hang.png',
                      await supplierPng(message),
                      'image/png',
                    );
                  } catch (e) {
                    if (context.mounted)
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
          icon: const Icon(Icons.image_outlined),
          label: const Text('Xuất ảnh PNG'),
        ),
      ],
    ),
  );
}
