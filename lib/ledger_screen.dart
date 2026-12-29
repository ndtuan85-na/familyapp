import 'field_caption.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'cloud_sync.dart';
import 'v2_api.dart';
import 'balance_screen.dart';

class LedgerScreen extends StatefulWidget {
  const LedgerScreen({super.key, this.focusDocumentId,this.internalUseOnly=false});
  final bool internalUseOnly;
  final String? focusDocumentId;

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  bool busy = false;
  final quantity = TextEditingController();
  final reason = TextEditingController();

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _collect(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final row=doc.data();
    Navigator.push(context,MaterialPageRoute(builder:(_)=>PartyDebtScreen(
      partyId:'${row['counterpartyId']}',partyName:'${row['counterpartyName']??row['counterpartyId']}',
      customer:row['kind']=='sale',
    )));
  }

  Future<void> _returnGoods(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final row = doc.data();
    final isSale = row['kind'] == 'sale';
    final lines = (row['lines'] as List? ?? const [])
        .map((line) => Map<String, dynamic>.from(line as Map))
        .toList();
    final returned =
        Map<String, dynamic>.from(row['returnedMilli'] as Map? ?? const {});
    var selectedIndex = -1;
    var restock = true;
    quantity.text = '1';
    reason.clear();
    final input = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: Text(isSale ? 'Nhận hàng khách trả' : 'Trả hàng nhà cung cấp'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            FieldCaption(label: 'Dòng hàng', child: DropdownButtonFormField<int>(
              isExpanded: true,
              decoration: const InputDecoration(),
              items: [
                for (var i = 0; i < lines.length; i++)
                  if (((lines[i]['quantityMilli'] as num?)?.toInt() ?? 0) -
                          ((returned['$i'] as num?)?.toInt() ?? 0) >
                      0)
                    DropdownMenuItem(
                      value: i,
                      child: Text(
                          '${lines[i]['productName'] ?? lines[i]['productId']} · ${lines[i]['unit'] ?? 'đơn vị'}'),
                    ),
              ],
              onChanged: (value) => refresh(() => selectedIndex = value ?? -1),
            )),
            const SizedBox(height: 12),
            FieldCaption(label: 'Số lượng trả', child: TextField(
              controller: quantity,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                
                helperText: 'Nhập theo đơn vị của dòng hàng gốc'),
            )),
            const SizedBox(height: 8),
            FieldCaption(label: 'Lý do trả (không bắt buộc)', child: TextField(
              controller: reason,
              maxLength: 160,
              decoration: const InputDecoration(
                
              ),
            )),
            if (isSale)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hàng còn bán được, nhập lại kho'),
                value: restock,
                onChanged: (value) => refresh(() => restock = value),
              ),
            Text(
              isSale
                  ? 'Tiền hoàn sẽ tự trừ công nợ khách trước; phần vượt công nợ được ghi là tiền đã hoàn.'
                  : 'Tiền trả NCC sẽ tự giảm công nợ trước; phần vượt công nợ được ghi là tiền NCC hoàn. Tồn kho sẽ giảm theo số lượng trả.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Đóng')),
            FilledButton(
              onPressed: () {
                final amount =
                    double.tryParse(quantity.text.trim().replaceAll(',', '.'));
                if (selectedIndex < 0 || amount == null || amount <= 0) return;
                Navigator.pop(dialogContext, {
                  'index': selectedIndex,
                  'quantityMilli': (amount * 1000).round(),
                  'restock': isSale && restock,
                  'reason': reason.text.trim(),
                });
              },
              child: const Text('Tạo phiếu trả'),
            ),
          ],
        ),
      ),
    );
    if (input == null) return;
    if (busy) return;
    setState(() => busy = true);
    final id = const Uuid().v4();
    try {
      final operation = isSale ? 'saleReturn' : 'purchaseReturn';
      final payload = {
        'idempotencyKey': id,
        'originalId': doc.id,
        'lines': [input],
      };
      final synced =
          await CloudSync.instance.queueAndSync(operation, payload, id: id);
      _message(synced
          ? 'Đã ghi phiếu trả. Tồn kho, công nợ và sổ tiền đã được cập nhật.'
          : 'Đã lưu phiếu trả trên thiết bị; sẽ tự đồng bộ khi có mạng. Mã $id.');
    } catch (error) {
      _message('Chưa lưu được phiếu trả: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.internalUseOnly?'Lịch sử xuất dùng / biếu tặng':'Sổ phiếu, thu tiền và trả hàng')),
        body: Column(children: [
          if(!widget.internalUseOnly) const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
                'Hoàn/trả hàng tạo chứng từ riêng, không xóa phiếu gốc. Phần tiền được đối trừ công nợ trước; thu/trả tiền thực hiện theo tổng công nợ từng đối tác.'),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: widget.focusDocumentId == null
                  ? (widget.internalUseOnly?FamilyApi.collection('documents').where('kind',isEqualTo:'internalUse').snapshots():FamilyApi.collection('documents').orderBy('createdAt', descending: true).limit(100).snapshots())
                  : FamilyApi.collection('documents').where(FieldPath.documentId, isEqualTo: widget.focusDocumentId).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError)
                  return Center(child: Text('${snapshot.error}'));
                if (!snapshot.hasData)
                  return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs.where((doc) {
                  final row = doc.data();
                  return (widget.internalUseOnly?['internalUse']:['sale', 'purchase', 'saleReturn', 'purchaseReturn','internalUse'])
                          .contains(row['kind']) &&
                      row['status'] == 'posted';
                }).toList()..sort((a,b){final x=a.data()['createdAt'],y=b.data()['createdAt'];return (y is Timestamp?y.millisecondsSinceEpoch:0).compareTo(x is Timestamp?x.millisecondsSinceEpoch:0);});
                if (docs.isEmpty)
                  return Center(child:Text(widget.internalUseOnly?'Chưa có phiếu xuất dùng / biếu tặng.':'Chưa có phiếu đã ghi sổ.'));
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final row = doc.data();
                    if(row['kind']=='internalUse'){
                      final lines=(row['lines'] as List? ?? []).whereType<Map>();
                      final stamp=row['createdAt'];
                      final cost=(row['inventoryValueRemovedVnd'] as num?)?.toInt()??0;
                      return Card(child:ListTile(
                        leading:const Icon(Icons.volunteer_activism_outlined),
                        title:Text('${row['reason']??'Xuất dùng'} · ${CloudSync.instance.personName(row['createdBy'] as String?)}'),
                        subtitle:Text([for(final l in lines)'${l['productName']} · ${NumberFormat('0.###','vi_VN').format(((l['baseMilli'] as num?)??0)/1000)} ${l['unit']}',if(stamp is Timestamp)DateFormat('dd/MM/yyyy HH:mm').format(stamp.toDate()),if('${row['note']??''}'.isNotEmpty)'${row['note']}', 'Giá vốn: ${NumberFormat.decimalPattern('vi_VN').format(cost)} đ','Mã: ${doc.id}'].join('\n')),
                      ));
                    }
                    final isReturn = row['kind'] == 'saleReturn' ||
                        row['kind'] == 'purchaseReturn';
                    if (isReturn) {
                      final saleReturn = row['kind'] == 'saleReturn';
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.assignment_return_outlined),
                          title: Text(saleReturn
                              ? 'Hoàn hàng khách trả · ${row['counterpartyName'] ?? ''}'
                              : 'Trả hàng nhà cung cấp · ${row['counterpartyName'] ?? ''}'),
                          subtitle: Text(
                              'Phiếu gốc ${row['originalId'] ?? ''} · ${row['cashRefundVnd'] ?? 0} đ tiền hoàn · mã ${doc.id}'),
                          trailing: Text('-${row['refundVnd'] ?? 0} đ'),
                        ),
                      );
                    }
                    final sale = row['kind'] == 'sale';
                    final lines = row['lines'] as List? ?? const [];
                    final returned = Map<String, dynamic>.from(
                        row['returnedMilli'] as Map? ?? const {});
                    final available = lines.asMap().entries.any((entry) {
                      final line = entry.value as Map;
                      return ((line['quantityMilli'] as num?)?.toInt() ?? 0) -
                              ((returned['${entry.key}'] as num?)?.toInt() ??
                                  0) >
                          0;
                    });
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  '${sale ? 'Bán' : 'Nhập'} · ${row['counterpartyName'] ?? row['counterpartyId'] ?? ''}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              Text('Mã phiếu: ${doc.id}'),
                              Text(
                                  'Còn nợ: ${(row['dueVnd'] as num?)?.toInt() ?? 0} đ'),
                              Text(
                                  'Mặt hàng: ${lines.length} dòng · đã trả ${returned.length} dòng'),
                              Wrap(spacing: 8, children: [
                                if ((row['dueVnd'] as num?)?.toInt() != 0)
                                  TextButton(
                                      onPressed:
                                          busy ? null : () => _collect(doc),
                                      child: Text(
                                          sale ? 'Công nợ khách' : 'Công nợ NCC')),
                                if (available)
                                  FilledButton.tonalIcon(
                                    onPressed:
                                        busy ? null : () => _returnGoods(doc),
                                    icon: const Icon(
                                        Icons.assignment_return_outlined),
                                    label: Text(sale
                                        ? 'Nhận hàng khách trả'
                                        : 'Trả hàng NCC'),
                                  ),
                              ]),
                            ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ]),
      );
}
