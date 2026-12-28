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
      return '${p['kind'] == 'collect' ? 'Thu khách' : 'Trả NCC'} · ${p['amountVnd'] ?? 0} đ · đối tác ${p['counterpartyId'] ?? ''}';
    if (op.type == 'saleReturn' || op.type == 'purchaseReturn') {
      final rows = (p['lines'] as List? ?? const []).length;
      return '${op.type == 'saleReturn' ? 'Khách trả' : 'Trả NCC'} · $rows dòng · phiếu gốc ${p['originalId'] ?? ''}';
    }
    return 'Mã phiếu ${p['orderId'] ?? op.id}';
  }

  bool _stockRejected(PendingOperation op)=>
      (op.lastError??'').contains('SALE_STOCK_LIMIT:')&&
      ((op.type=='createOrder'&&op.payload['kind']=='sale')||op.type=='confirmOrder');

  bool _revisionRejected(PendingOperation op)=>['confirmOrder','cancelOrder'].contains(op.type)&&(op.lastError??'').contains('SALE_REVISION_CONFLICT:');

  bool _paymentConflict(PendingOperation op)=>op.type=='confirmOrder'&&(op.lastError??'').contains('DELIVERY_PAYMENT_CONFLICT:');

  bool _settlementRejected(PendingOperation op)=>op.type=='settlement'&&(op.lastError??'').contains('SETTLEMENT_LIMIT:');

  Future<void> _discard(PendingOperation op) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Bỏ thao tác bị từ chối?'),
      content:Text(_paymentConflict(op)?'Chỉ bỏ yêu cầu giao trùng nếu đã kiểm tra số tiền thực thu. Khoản tiền chưa ghi nhận phải thu vào công nợ hoặc đối soát quỹ riêng. Không sửa đơn đã giao.':_revisionRejected(op)?'Đơn đã được sửa sau khi lưu thao tác này. Bỏ yêu cầu cũ, mở đơn và kiểm tra nội dung mới trước khi xác nhận hoặc hủy. Không xóa đơn trên máy chủ.':_settlementRejected(op)?'Chỉ bỏ yêu cầu thu/trả chưa được ghi trên máy chủ nếu nhập nhầm hoặc đã đối soát và ghi nhận đúng ở phiếu khác. Nếu tiền thật đã trả/thu nhưng chưa ghi nhận, hãy giữ lại để xử lý.':op.type=='confirmOrder'?'Chỉ bỏ yêu cầu xác nhận giao hàng chờ gửi; đơn vẫn còn trên máy chủ.':'Chỉ bỏ phiếu bán chưa được máy chủ nhận vì vượt tồn. Sau đó tạo lại với số lượng đúng.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Giữ lại')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Bỏ thao tác'))],
    ));
    if(ok!=true||!mounted)return;
    setState(()=>retrying=true);
    try{if(_paymentConflict(op)){await CloudSync.instance.discardDeliveryPaymentConflict(op.id);}else if(_revisionRejected(op)){await CloudSync.instance.discardSaleRevisionConflict(op.id);}else if(_settlementRejected(op)){await CloudSync.instance.discardSettlementRejectedOperation(op.id);}else{await CloudSync.instance.discardStockRejectedOperation(op.id);}}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
    finally{if(mounted)setState(()=>retrying=false);}
  }

  Future<void> _retry() async {
    if (retrying) return;
    setState(() => retrying = true);
    try {
      final pending=await _allPending();
      if(pending.any(_settlementRejected)){
        if(!mounted)return;
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Đối soát phiếu thu/trả'),content:const Text('Có phiếu bị từ chối. Chỉ thử lại nếu đã đối chiếu khoản tiền thật và chắc chắn chưa ghi bằng phiếu khác.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Quay lại')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Thử lại'))]));
        if(ok!=true)return;
      }
      final completed = await CloudSync.instance.sync(retryRejectedSettlement:true);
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
                    trailing: (_stockRejected(op)||_settlementRejected(op)||_revisionRejected(op)||_paymentConflict(op))?TextButton(onPressed:retrying?null:()=>_discard(op),child:const Text('Bỏ thao tác')):null,
                  )),
              ]);
            },
          ),
        ),
      );
}
