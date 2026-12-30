import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'cloud_sync.dart';
import 'customer_groups.dart';
import 'server_transaction.dart';

String groupCatalogKey(String name) => base64Url
    .encode(utf8.encode(normalizeCustomerGroup(name).toLowerCase()))
    .replaceAll('=', '');
String checkedGroupName(String value) {
  if (value.trim().isEmpty) throw StateError('Nhập tên nhóm khách.');
  final name = normalizeCustomerGroup(value);
  if (name.length > 60) throw StateError('Tên nhóm tối đa 60 ký tự.');
  return name;
}

/// Only independent catalog metadata; never modifies customer/order/stock or cash.
Future<String> createCustomerGroup(
  String raw,
  String household,
  String actor,
) async {
  FamilyServer.session(household, actor);
  final name = checkedGroupName(raw);
  if (defaultCustomerGroups.contains(name)) return name;
  final ref = FamilyServer.root(
    household,
  ).collection('customerGroups').doc(groupCatalogKey(name));
  return FamilyServer.runTransaction<String>((tx) async {
    FamilyServer.session(household, actor);
    final old = await tx.get(ref);
    if (old.exists) return old.data()!['name'] as String;
    tx.set(ref, {'name': name, 'createdBy': actor, 'createdAt': serverStamp});
    return name;
  });
}

/// Catalog names remain available even before any customers are assigned.
class CustomerGroupOptions extends StatefulWidget {
  const CustomerGroupOptions({
    super.key,
    required this.existing,
    required this.builder,
  });
  final Iterable<String> existing;
  final Widget Function(BuildContext, List<String>, bool) builder;
  @override
  State<CustomerGroupOptions> createState() => _CustomerGroupOptionsState();
}

class _CustomerGroupOptionsState extends State<CustomerGroupOptions> {
  late final h = CloudSync.instance.householdId,
      a = CloudSync.instance.currentUser?.uid;
  late final Stream<QuerySnapshot<Map<String, dynamic>>>? stream =
      h == null || a == null
      ? null
      : FamilyServer.root(h!).collection('customerGroups').snapshots();
  @override
  Widget build(BuildContext context) {
    if (h != CloudSync.instance.householdId ||
        a != CloudSync.instance.currentUser?.uid)
      return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (ctx, s) {
        final records = s.data?.docs ?? [];
        final groups = customerGroups([
          for (final g in widget.existing) {'group': g},
          for (final d in records) {'group': d.data()['name']},
        ]);
        return widget.builder(ctx, groups, s.hasError);
      },
    );
  }
}

Future<String?> showAddCustomerGroup(
  BuildContext context,
  Iterable<String> existing,
) async {
  final h = CloudSync.instance.householdId,
      a = CloudSync.instance.currentUser?.uid;
  if (h == null || a == null) return null;
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AddGroupDialog(
      existing: existing,
      save: (name) => createCustomerGroup(name, h, a),
    ),
  );
}

class _AddGroupDialog extends StatefulWidget {
  const _AddGroupDialog({required this.existing, required this.save});
  final Iterable<String> existing;
  final Future<String> Function(String) save;
  @override
  State<_AddGroupDialog> createState() => _AddGroupDialogState();
}

class _AddGroupDialogState extends State<_AddGroupDialog> {
  final c = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    try {
      final name = checkedGroupName(c.text);
      final matches = widget.existing.where(
        (g) => g.toLowerCase() == name.toLowerCase(),
      );
      setState(() {
        busy = true;
        error = null;
      });
      final result = await widget.save(matches.isEmpty ? name : matches.first);
      if (mounted) Navigator.pop(context, result);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = e is FirebaseException && e.code == 'permission-denied'
              ? 'Chưa có quyền danh mục nhóm. Kiểm tra phiên đăng nhập và Publish Firestore Rules bản mới.'
              : e is StateError
              ? e.message.toString()
              : 'Chưa lưu được nhóm. Kiểm tra mạng và thử lại.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Thêm nhóm khách hàng'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: c,
              enabled: !busy,
              autofocus: true,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Tên nhóm',
                hintText: 'Ví dụ: Khu C, Khách ngoài viện',
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Đang lưu…' : 'Lưu nhóm'),
        ),
      ],
    ),
  );
}

class CustomerGroupCatalogScreen extends StatefulWidget {
  const CustomerGroupCatalogScreen({super.key, required this.known});
  final List<String> known;
  @override
  State<CustomerGroupCatalogScreen> createState() =>
      _CustomerGroupCatalogScreenState();
}

class _CustomerGroupCatalogScreenState
    extends State<CustomerGroupCatalogScreen> {
  late final customers = FamilyServer.root(
    FamilyServer.hid,
  ).collection('customers').snapshots();
  final added = <String>{};
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nhóm khách hàng')),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: customers,
      builder: (ctx, s) {
        final rows = s.data?.docs ?? [];
        return CustomerGroupOptions(
          existing: [
            ...widget.known,
            ...added,
            ...rows.map((d) => customerGroup(d.data())),
          ],
          builder: (ctx, groups, failed) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FilledButton.icon(
                onPressed: () async {
                  final result = await showAddCustomerGroup(context, groups);
                  if (result != null && mounted) {
                    setState(() => added.add(result));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Đã lưu nhóm $result')),
                    );
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('Thêm nhóm khách hàng'),
              ),
              const SizedBox(height: 12),
              if (failed)
                const Text(
                  'Chưa đọc được danh mục nhóm mới. Kiểm tra kết nối hoặc Firestore Rules.',
                  style: TextStyle(color: Colors.deepOrange),
                ),
              for (final group in groups)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups_outlined),
                    title: Text(group),
                    subtitle: Text(
                      defaultCustomerGroups.contains(group)
                          ? 'Nhóm mặc định'
                          : 'Nhóm khách hàng',
                    ),
                    trailing: Text(
                      s.hasData && !s.hasError
                          ? '${rows.where((d) => customerGroup(d.data()) == group).length} khách'
                          : '—',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
