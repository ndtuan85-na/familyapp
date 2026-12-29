import 'money_input.dart';
import 'field_caption.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'cloud_sync.dart';
import 'internal_use.dart';
import 'v2_api.dart';

const _expenseCategories = <String>[
  'Gửi hàng theo xe',
  'Vận chuyển / xăng dầu',
  'Đá lạnh',
  'Bao bì / thùng xốp',
  'Nhân công / bốc xếp',
  'Phí chợ / bến cá',
  'Điện / nước',
  'Thuê mặt bằng / kho',
  'Hư hỏng / hao hụt',
  'Hao phí khác',
  'Sửa chữa / dụng cụ',
  'Điện thoại / internet',
  'Khác',
];

String _money(int amount) =>
    '${NumberFormat.decimalPattern('vi_VN').format(amount)} đ';

class ExpenseManagementScreen extends StatefulWidget {
  const ExpenseManagementScreen({super.key,this.startWithAdd=false});
  final bool startWithAdd;
  @override
  State<ExpenseManagementScreen> createState() =>
      _ExpenseManagementScreenState();
}

class _ExpenseManagementScreenState extends State<ExpenseManagementScreen> {
  @override void initState(){super.initState();if(widget.startWithAdd)WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)_addExpense();});}
  int tab = 0;
  String? activePreset = 'Tháng này';
  late DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late DateTime through = DateTime.now();

  DateTime? _stamp(dynamic value) =>
      value is Timestamp ? value.toDate().toLocal() : null;

  Future<void> _chooseRange() async {
    final now = DateTime.now();
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2018),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(start: from, end: through),
      helpText: 'Chọn kỳ xem báo cáo',
      saveText: 'Áp dụng',
    );
    if (result != null) {
      setState(() {
        from =
            DateTime(result.start.year, result.start.month, result.start.day);
        through = DateTime(result.end.year, result.end.month, result.end.day);
        activePreset = null;
      });
    }
  }

  void _preset(String preset) {
    final today = DateTime.now();
    setState(() {
      activePreset = preset;
      if (preset == 'Hôm nay') {
        from = DateTime(today.year, today.month, today.day);
        through = from;
      } else if (preset == '7 ngày') {
        through = DateTime(today.year, today.month, today.day);
        from = through.subtract(const Duration(days: 6));
      } else if (preset == 'Tháng này') {
        from = DateTime(today.year, today.month, 1);
        through = DateTime(today.year, today.month, today.day);
      } else {
        from = DateTime(today.year, 1, 1);
        through = DateTime(today.year, today.month, today.day);
      }
    });
  }

  Future<void> _addExpense() async {
    final amount = MoneyController();
    final note = TextEditingController();
    final customCategory = TextEditingController();
    var category = _expenseCategories.first;
    var periodType = 'day';
    var appliesOn = DateTime.now();
    final input = await showDialog<_ExpenseInput>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Ghi nhận chi phí'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'Ghi phí xe, ship và chi phí chung đã thực trả. Khoản này tự ghi chi vào quỹ tài khoản đang đăng nhập. Không ghi lại khoản đã có trong phiếu nhập hoặc phiếu trả nợ.'),
              ),
              const SizedBox(height: 12),
              FieldCaption(label: 'Loại chi phí', child: DropdownButtonFormField<String>(
                value: category,
                isExpanded: true,
                decoration: const InputDecoration(),
                items: _expenseCategories
                    .map((value) =>
                        DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) =>
                    update(() => category = value ?? category),
              )),
              if (category == 'Khác') ...[
                const SizedBox(height: 12),
                FieldCaption(label: 'Tên khoản chi *', child: TextField(
                  controller: customCategory,
                  textCapitalization: TextCapitalization.sentences,
                  decoration:
                      const InputDecoration(),
                )),
              ],
              const SizedBox(height: 12),
              FieldCaption(label: 'Số tiền (VND)', child: TextField(
                controller: amount,
                keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
                decoration: const InputDecoration(
                  
                  hintText: 'Ví dụ: 150000'),
              )),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'day', label: Text('Theo ngày')),
                  ButtonSegment(value: 'month', label: Text('Theo tháng')),
                ],
                selected: {periodType},
                onSelectionChanged: (value) =>
                    update(() => periodType = value.first),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text(
                    periodType == 'day' ? 'Ngày áp dụng' : 'Tháng áp dụng'),
                subtitle: Text(periodType == 'day'
                    ? DateFormat('dd/MM/yyyy').format(appliesOn)
                    : DateFormat('MM/yyyy').format(appliesOn)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: appliesOn,
                    firstDate: DateTime(2018),
                    lastDate: DateTime(DateTime.now().year + 5),
                    helpText: periodType == 'day'
                        ? 'Chọn ngày áp dụng'
                        : 'Chọn tháng áp dụng',
                  );
                  if (picked != null) update(() => appliesOn = picked);
                },
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  periodType == 'month'
                      ? 'Đây là khoản cho riêng một tháng; nếu lặp lại, ghi thêm phiếu cho tháng sau. Báo cáo phân bổ theo số ngày trong kỳ xem.'
                      : 'Khoản chi được tính đúng vào ngày đã chọn.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              FieldCaption(label: 'Ghi chú (không bắt buộc)', child: TextField(
                controller: note,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  
                  hintText: 'Nội dung, người nhận hoặc chứng từ'),
              )),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Hủy')),
            FilledButton(
              onPressed: () {
                final amountValue =
                    int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), ''));
                final chosenCategory =
                    category == 'Khác' ? customCategory.text.trim() : category;
                if (amountValue == null ||
                    amountValue <= 0 ||
                    chosenCategory.isEmpty) return;
                Navigator.pop(
                    dialogContext,
                    _ExpenseInput(
                      category: chosenCategory,
                      amount: amountValue,
                      note: note.text.trim(),
                      periodType: periodType,
                      appliesOn: appliesOn,
                    ));
              },
              child: const Text('Lưu chi phí'),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    note.dispose();
    customCategory.dispose();
    if (input == null || !mounted) return;
    try {
      final key = input.periodType == 'day'
          ? DateFormat('yyyy-MM-dd').format(input.appliesOn)
          : DateFormat('yyyy-MM').format(input.appliesOn);
      final id = const Uuid().v4();
      final synced = await CloudSync.instance.queueAndSync(
          'createExpense',
          {
            'idempotencyKey': id,
            'category': input.category,
            'amountVnd': input.amount,
            'note': input.note,
            'periodType': input.periodType,
            'periodKey': key,
          },
          id: id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(synced
                  ? 'Đã lưu chi phí vào sổ trực tuyến.'
                  : 'Đã lưu chi phí trên thiết bị. Sẽ tự đồng bộ khi có mạng.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Chưa lưu được chi phí: $error')),
        );
      }
    }
  }

  int _expenseInRange(Map<String, dynamic> row) {
    final amount = (row['amountVnd'] as num?)?.toInt() ?? 0;
    final key = '${row['periodKey'] ?? ''}';
    if (row['periodType'] != 'month') {
      final day = DateTime.tryParse(key);
      if (day == null || day.isBefore(from) || day.isAfter(through)) return 0;
      return amount;
    }
    final parts = key.split('-');
    if (parts.length != 2) return 0;
    final year = int.tryParse(parts[0]), month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) return 0;
    final start = DateTime(year, month, 1);
    final end = DateTime(year, month + 1, 0);
    if (end.isBefore(from) || start.isAfter(through)) return 0;
    final overlapStart = start.isAfter(from) ? start : from;
    final overlapEnd = end.isBefore(through) ? end : through;
    final overlapDays = overlapEnd.difference(overlapStart).inDays + 1;
    return (amount * overlapDays / end.day).round();
  }

  @override
  Widget build(BuildContext context) {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return const Scaffold(
          body: Center(
              child: Text(
                  'Đăng nhập tài khoản gia đình để quản lý chi phí và báo cáo.')));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Chi phí & lợi nhuận')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        icon: const Icon(Icons.add),
        label: const Text('Ghi chi phí'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Báo cáo')),
              ButtonSegment(value: 1, label: Text('Khoản chi')),
            ],
            selected: {tab},
            onSelectionChanged: (value) => setState(() => tab = value.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final label in [
                  'Hôm nay',
                  '7 ngày',
                  'Tháng này',
                  'Năm nay'
                ])
                  ChoiceChip(
                      label: Text(label),
                      selected: activePreset == label,
                      onSelected: (_) => _preset(label)),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: Text(
                      '${DateFormat('dd/MM/yy').format(from)} – ${DateFormat('dd/MM/yy').format(through)}'),
                  onPressed: _chooseRange,
                ),
              ]),
        ),
        Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FamilyApi.collection('documents').snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError)
              return Center(
                  child:
                      Text('Không đọc được sổ trực tuyến: ${snapshot.error}'));
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final all = snapshot.data!.docs.map((doc) => doc.data()).toList();
            final rangeExpenses = all
                .where((row) =>
                    row['kind'] == 'expense' &&
                    row['status'] == 'posted' &&
                    _expenseInRange(row) > 0)
                .toList()
              ..sort(
                  (a, b) => '${b['periodKey']}'.compareTo('${a['periodKey']}'));
            var revenue = 0, cogs = 0, expenses = 0;
            final byCategory = <String, int>{};
            for (final row in rangeExpenses) {
              final amount = _expenseInRange(row);
              expenses += amount;
              final category = '${row['category'] ?? 'Khác'}';
              byCategory[category] = (byCategory[category] ?? 0) + amount;
            }
            final personalUse=InternalUseTotals();
            for (final row in all) {
              if (row['status'] != 'posted') continue;
              if(row['kind']=='internalUse'){
                final date=_stamp(row['createdAt']);
                if(date!=null&&!date.isBefore(from)&&date.isBefore(through.add(const Duration(days:1))))personalUse.add(row);
              } else if (row['kind'] == 'sale') {
                final date = _stamp(row['createdAt']);
                if (date == null ||
                    date.isBefore(from) ||
                    date.isAfter(through.add(const Duration(days: 1))))
                  continue;
                final lines = (row['lines'] as List? ?? const []);
                final gross = ((row['summary'] as Map?)?['grossVnd'] as num?)
                        ?.toInt() ??
                    lines.fold<int>(
                        0,
                        (sum, line) =>
                            sum +
                            (((line as Map)['total'] as num?)?.toInt() ?? 0));
                revenue += gross + ((row['surchargeVnd'] as num?)?.toInt() ?? 0) - ((row['discountVnd'] as num?)?.toInt() ?? 0);
                cogs += lines.fold<int>(
                    0,
                    (sum, line) =>
                        sum +
                        (((line as Map)['cogsVnd'] as num?)?.toInt() ?? 0));
              } else if (row['kind'] == 'saleReturn') {
                final date = _stamp(row['createdAt']);
                if (date == null ||
                    date.isBefore(from) ||
                    date.isAfter(through.add(const Duration(days: 1))))
                  continue;
                revenue -= (row['refundVnd'] as num?)?.toInt() ?? 0;
                cogs -= (row['cogsReversedVnd'] as num?)?.toInt() ?? 0;
              } else if (row['kind'] == 'purchaseReturn') {
                final date = _stamp(row['createdAt']);
                if (date == null ||
                    date.isBefore(from) ||
                    date.isAfter(through.add(const Duration(days: 1)))) {
                  continue;
                }
                // A mismatch between the supplier credit and the weighted
                // average inventory value removed is recognized in profit.
                cogs -= (row['profitAdjustmentVnd'] as num?)?.toInt() ?? 0;
              }
            }
            final profit = revenue - cogs - expenses;
            return ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                children: [
                  Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'KẾT QUẢ KINH DOANH · ${DateFormat('dd/MM/yyyy').format(from)} – ${DateFormat('dd/MM/yyyy').format(through)}',
                                  style:
                                      Theme.of(context).textTheme.labelLarge),
                              const SizedBox(height: 10),
                              _metric('Doanh thu thuần', revenue),
                              _metric('Giá vốn hàng đã bán', cogs),
                              _metric('Chi phí hoạt động', expenses),
                              const Divider(),
                              _metric('Lợi nhuận ước tính', profit,
                                  strong: true),
                              const Divider(),
                              _metric('Gia đình ăn / sử dụng',personalUse.family),
                              _metric('Biếu tặng người nhà',personalUse.gifts),
                              if(personalUse.other!=0)_metric('Xuất dùng khác',personalUse.other),
                              _metric('Tổng giá vốn xuất dùng',personalUse.total),
                              _metric('Lãi còn lại sau sử dụng / biếu',profit-personalUse.total,strong:true),
                              const Text('Không phát sinh chi tiền lần nữa; không đưa vào chi phí hoạt động.'),
                            ]),
                      )),
                  if (tab == 0) ...[
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Chi phí theo loại',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 8),
                                if (byCategory.isEmpty)
                                  const Text('Chưa có chi phí trong kỳ.'),
                                for (final entry
                                    in byCategory.entries.toList()
                                      ..sort(
                                          (a, b) => b.value.compareTo(a.value)))
                                  _metric(entry.key, entry.value),
                              ],
                            ))),
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Cách tính',
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                const SizedBox(height: 4),
                                const Text(
                                    'Lợi nhuận ước tính = doanh thu thuần − giá vốn hàng đã bán − chi phí trong kỳ. Tiền khách trả nợ không tính là doanh thu lần nữa.'),
                                const SizedBox(height: 4),
                                const Text(
                                    'Chi phí theo tháng được phân bổ theo số ngày của kỳ đang xem.'),
                              ],
                            ))),
                  ],
                  if (tab == 1) ...[
                    if (rangeExpenses.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                              child: Text('Chưa có khoản chi trong kỳ.'))),
                    for (final row in rangeExpenses)
                      Card(
                          child: ListTile(
                        leading: const CircleAvatar(
                            child: Icon(Icons.payments_outlined)),
                        title: Text(
                            '${row['category'] ?? 'Khác'} · ${_money(_expenseInRange(row))}'),
                        subtitle: Text(
                            '${row['periodType'] == 'month' ? 'Chi phí tháng ${row['periodKey']}' : 'Ngày ${row['periodKey']}'}${'${row['note'] ?? ''}'.trim().isEmpty ? '' : '\n${row['note']}'}'),
                        isThreeLine: '${row['note'] ?? ''}'.trim().isNotEmpty,
                        trailing: row['periodType'] == 'month'
                            ? Tooltip(
                                message:
                                    'Số tiền tháng đầy đủ: ${_money((row['amountVnd'] as num?)?.toInt() ?? 0)}',
                                child: const Icon(Icons.info_outline))
                            : null,
                      )),
                  ],
                ]);
          },
        )),
      ]),
    );
  }

  Widget _metric(String label, int amount, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: strong
                      ? const TextStyle(fontWeight: FontWeight.w800)
                      : null)),
          Text(_money(amount),
              style: TextStyle(
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w600)),
        ]),
      );
}

class _ExpenseInput {
  final String category;
  final int amount;
  final String note;
  final String periodType;
  final DateTime appliesOn;
  const _ExpenseInput(
      {required this.category,
      required this.amount,
      required this.note,
      required this.periodType,
      required this.appliesOn});
}
