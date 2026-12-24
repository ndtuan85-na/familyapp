import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'cloud_sync.dart';
import 'models.dart';
import 'store.dart';

class PendingSyncScreen extends StatefulWidget {
  const PendingSyncScreen({super.key});
  @override
  State<PendingSyncScreen> createState() => _PendingSyncScreenState();
}

class _PendingSyncScreenState extends State<PendingSyncScreen> {
  bool retrying = false;

  Future<List<PendingOperation>> _allPending() async {
    final user = CloudSync.instance.currentUser;
    final householdId = CloudSync.instance.householdId;
    if (user == null || householdId == null) return [];
    final current = await Store.instance.pendingOperations(
      uid: user?.uid,
      householdId: householdId,
    );
    final legacy = await Store.instance.pending();
    return [
      ...legacy.map((entry) => PendingOperation(
            id: entry.id,
            uid: user?.uid ?? '',
            householdId: householdId ?? '',
            type: 'legacy:${entry.kind}',
            payload: entry.data,
            createdAt: entry.createdAt,
            attempts: 0,
          )),
      ...current,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  String _label(String type) => switch (type) {
        _ when type.startsWith('legacy:') => 'Dữ liệu offline cũ',
        'createOrder' => 'Phiếu nhập/bán',
        'confirmOrder' => 'Xác nhận nhập/xuất',
        'cancelOrder' => 'Hủy phiếu',
        'settlement' => 'Phiếu thu/trả nợ',
        'createExpense' => 'Phiếu chi phí',
        'saleReturn' => 'Hoàn hàng khách trả',
        'purchaseReturn' => 'Trả hàng nhà cung cấp',
        _ => 'Thao tác chưa rõ',
      };

  String _summary(PendingOperation op) {
    final p = op.payload;
    if (op.type.startsWith('legacy:')) {
      return '${op.type.substring('legacy:'.length)} · mã ${op.id}';
    }
    if (op.type == 'createOrder') {
      final kind = p['kind'] == 'purchase' ? 'Nhập' : 'Bán';
      final rows = (p['lines'] as List? ?? const []).length;
      return '$kind · $rows mặt hàng · mã ${op.id}';
    }
    if (op.type == 'createExpense')
      return '${p['category'] ?? 'Chi phí'} · ${p['amountVnd'] ?? 0} đ';
    if (op.type == 'settlement')
      return '${p['kind'] == 'collect' ? 'Thu khách' : 'Trả NCC'} · ${p['amountVnd'] ?? 0} đ';
    if (op.type == 'saleReturn' || op.type == 'purchaseReturn') {
      final rows = (p['lines'] as List? ?? const []).length;
      return '${op.type == 'saleReturn' ? 'Khách trả' : 'Trả NCC'} · $rows dòng · phiếu gốc ${p['originalId'] ?? ''}';
    }
    return 'Mã phiếu ${p['orderId'] ?? op.id}';
  }

  Future<void> _retry() async {
    if (retrying) return;
    setState(() => retrying = true);
    try {
      final completed = await CloudSync.instance.sync();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(completed > 0
              ? 'Đã đồng bộ $completed thao tác.'
              : 'Chưa đồng bộ được. Các phiếu vẫn được giữ trên thiết bị để thử lại. ${CloudSync.instance.lastSyncError ?? ''}'),
        ));
    } finally {
      if (mounted) setState(() => retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Phiếu chờ đồng bộ')),
        body: StreamBuilder<void>(
          stream: Store.instance.changes.stream,
          builder: (context, _) => FutureBuilder<List<PendingOperation>>(
            future: _allPending(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('Không đọc được hàng đợi SQLite: ${snapshot.error}')));
              }
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator());
              final operations = snapshot.data!;
              return ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                          'Phiếu được ghi vào bộ nhớ trên thiết bị trước. Ứng dụng sẽ thử gửi lại khi có mạng. Nếu Firebase chưa nhận được, phiếu vẫn nằm ở đây và không bị xóa.'),
                    )),
                const SizedBox(height: 8),
                if (CloudSync.instance.lastSyncError != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                          'Lần đồng bộ gần nhất chưa xong: ${CloudSync.instance.lastSyncError}'),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: retrying || operations.isEmpty ? null : _retry,
                  icon: retrying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync),
                  label: Text(retrying ? 'Đang đồng bộ…' : 'Thử đồng bộ ngay'),
                ),
                const SizedBox(height: 12),
                if (operations.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                          child: Text('Không có phiếu nào đang chờ đồng bộ.'))),
                for (final op in operations)
                  Card(
                      child: ListTile(
                    leading: const CircleAvatar(
                        child: Icon(Icons.cloud_upload_outlined)),
                    title: Text(_label(op.type)),
                    subtitle: Text(
                        '${_summary(op)}\nĐã thử ${op.attempts} lần · lưu ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(op.createdAt).toLocal())}${op.lastError == null ? '' : '\nLỗi gần nhất: ${op.lastError}'}'),
                    isThreeLine: true,
                  )),
              ]);
            },
          ),
        ),
      );
}
