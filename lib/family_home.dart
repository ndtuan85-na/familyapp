import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'account_panel.dart';
import 'app_update.dart';
import 'balance_screen.dart';
import 'brand_logo.dart';
import 'cloud_sync.dart';
import 'dashboard_metrics.dart';
import 'delivery_planner_screen.dart';
import 'expense_management_screen.dart';
import 'ledger_screen.dart';
import 'master_data_screen.dart';
import 'models.dart';
import 'order_management_screen.dart';
import 'pending_sync_screen.dart';
import 'price_backup_screen.dart';
import 'screens.dart' show HomeScreen;
import 'store.dart';
import 'v2_screen.dart';

const _green = Color(0xff076f62);
const _ink = Color(0xff193b36);
final _money = NumberFormat.decimalPattern('vi_VN');
String _vnd(int n) => '${_money.format(n)} đ';
String _quantity(int n) => NumberFormat('0.###', 'vi_VN').format(n / 1000);
typedef _Snapshot = QuerySnapshot<Map<String, dynamic>>;

class FamilyHomeScreen extends StatefulWidget {
  const FamilyHomeScreen({super.key});
  @override
  State<FamilyHomeScreen> createState() => _FamilyHomeScreenState();
}

class _FamilyHomeScreenState extends State<FamilyHomeScreen> with WidgetsBindingObserver {
  final sync = CloudSync.instance;
  int tab = 0;
  String? updateVersion;
  bool refreshing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sync.sessionRevision.addListener(_sessionChanged);
    _checkUpdate();
  }
  void _sessionChanged() {
    if (mounted) setState(() {});
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sync.sessionRevision.removeListener(_sessionChanged);
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (mounted) setState(() {});
      _checkUpdate();
    }
  }
  Future<void> _checkUpdate() async {
    final version = await availableAppVersion();
    if (mounted && version != null) setState(() => updateVersion = version);
  }
  bool get linked => sync.ready && sync.currentUser != null && sync.householdId != null;

  Future<void> _open(Widget page, {bool requiresAccount = true}) async {
    if (requiresAccount && !linked) {
      await showFamilyAccount(context);
      if (!mounted || !linked) return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) {
      setState(() {});
      _checkUpdate();
    }
  }

  Future<void> _refresh() async {
    if (!linked || refreshing) return;
    setState(() => refreshing = true);
    try {
      final result = await sync.sync();
      if (!mounted) return;
      final error = sync.lastSyncError;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error == null
          ? (result == 0 ? 'Đã kiểm tra hàng đợi đồng bộ.' : 'Đã đồng bộ $result thao tác.')
          : 'Còn dữ liệu chưa đồng bộ. Kiểm tra hàng đợi.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Chưa đồng bộ được: $e')));
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  Widget _tile(String name, String detail, IconData icon, Widget page, {bool requiresAccount = true}) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: _iconBox(icon),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(detail),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: () => _open(page, requiresAccount: requiresAccount),
    ),
  );

  Widget _action(String name, IconData icon, String kind) => Expanded(
    child: FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 62),
        backgroundColor: kind == 'purchase' ? const Color(0xffe4f1ec) : _green,
        foregroundColor: kind == 'purchase' ? _green : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14)),
      onPressed: () => _open(BookkeepingScreen(initialKind: kind)),
      icon: Icon(icon), label: Text(name, textAlign: TextAlign.center),
    ),
  );

  Widget _quickActions() => Row(children: [
    _action('Nhập hàng', Icons.call_received, 'purchase'),
    const SizedBox(width: 10),
    _action('Bán hàng', Icons.call_made, 'sale'),
  ]);

  Widget _overview() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(DateFormat('dd/MM/yyyy').format(DateTime.now()), style: const TextStyle(color: Color(0xff6b817c), fontWeight: FontWeight.w600)),
    const SizedBox(height: 3),
    Text('Tổng quan kinh doanh', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: _ink)),
    const SizedBox(height: 16),
    _quickActions(),
    const SizedBox(height: 14),
    if (!linked)
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.cloud_off_outlined, color: _green, size: 32),
          const SizedBox(height: 10),
          const Text('Sổ kinh doanh chung', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const Text('Đăng nhập để xem dữ liệu của hai vợ chồng trên mọi thiết bị.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => showFamilyAccount(context), child: const Text('Đăng nhập')),
        ],
      )))
    else ...[
      _SyncCard(key: ValueKey('sync-${sync.currentUser!.uid}-${sync.householdId}'), userId: sync.currentUser!.uid,
        householdId: sync.householdId!, onOpen: () => _open(const PendingSyncScreen()), onRefresh: _refresh, refreshing: refreshing),
      const SizedBox(height: 12),
      _OverviewData(key: ValueKey('overview-${sync.currentUser!.uid}-${sync.householdId}'), householdId: sync.householdId!,
        onOrders: () => _open(const OrderManagementScreen(initialKind: 'purchase')), onSales: () => _open(const OrderManagementScreen(initialKind: 'sale')), onBalances: () => _open(const BalanceScreen()), onStock: () => setState(() => tab = 2)),
    ],
    const SizedBox(height: 18),
    _heading('Quản lý'),
    _tile('Phiếu nhập', 'Đã nhập, sửa phiếu, trả hàng NCC', Icons.move_to_inbox_outlined, const OrderManagementScreen(initialKind: 'purchase')),
    _tile('Đơn bán & giao hàng', 'Chưa giao, đã giao, quá hẹn · xuất danh sách', Icons.local_shipping_outlined, const OrderManagementScreen(initialKind: 'sale')),
    _tile('Công nợ & thu trả', 'Khách hàng, nhà cung cấp', Icons.account_balance_wallet_outlined, const BalanceScreen()),
    _tile('Chi phí & lợi nhuận', 'Báo cáo theo kỳ', Icons.query_stats, const ExpenseManagementScreen()),
  ]);

  Widget _orders() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _heading('Nhập và bán hàng'), _quickActions(), const SizedBox(height: 18),
    _tile('Phiếu nhập', 'Đã nhập, sửa phiếu, trả hàng NCC', Icons.move_to_inbox_outlined, const OrderManagementScreen(initialKind: 'purchase')),
    _tile('Đơn bán & giao hàng', 'Chưa giao, đã giao, quá hẹn · xuất danh sách', Icons.local_shipping_outlined, const OrderManagementScreen(initialKind: 'sale')),
    _tile('Lịch hẹn riêng', 'Nhắc hẹn cho khách, không thay thế đơn bán', Icons.calendar_month_outlined, const DeliveryPlannerScreen()),
    _tile('Sổ chứng từ / hoàn hàng', 'Lịch sử nhập xuất, trả hàng', Icons.receipt_long_outlined, const LedgerScreen()),
    _tile('Phiếu chờ đồng bộ', 'Giao dịch còn trên thiết bị', Icons.cloud_upload_outlined, const PendingSyncScreen()),
  ]);

  Widget _inventory() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _heading('Kho hàng'),
    _tile('Danh mục hải sản', 'Thêm và cập nhật đơn vị, giá', Icons.inventory_2_outlined, const MasterDataScreen()),
    if (linked) _InventoryData(key: ValueKey('inv-${sync.currentUser!.uid}-${sync.householdId}'), householdId: sync.householdId!)
    else const Card(child: ListTile(title: Text('Đăng nhập để xem tồn kho chung'))),
  ]);

  Widget _more() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _heading('Quản lý & cài đặt'),
    Card(child: ListTile(
      leading: _iconBox(Icons.person_outline),
      title: Text(sync.currentUser?.email ?? 'Tài khoản gia đình', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(linked ? 'Hộ: ${sync.householdId}' : 'Đăng nhập'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showFamilyAccount(context),
    )),
    _tile('Khách hàng', 'Thông tin và danh sách khách', Icons.people_outline, const MasterDataScreen(initialTab: 1)),
    _tile('Nhà cung cấp', 'Danh mục đối tác nhập hàng', Icons.storefront_outlined, const MasterDataScreen(initialTab: 2)),
    _tile('Công nợ', 'Thu tiền, trả tiền', Icons.account_balance_wallet_outlined, const BalanceScreen()),
    _tile('Chi phí & lợi nhuận', 'Báo cáo kinh doanh', Icons.bar_chart, const ExpenseManagementScreen()),
    _tile('Bảng giá', 'Tra cứu giá bán', Icons.price_change_outlined, const PriceListScreen()),
    _tile('Sổ chứng từ & sao lưu', 'Xuất dữ liệu, kiểm tra bản sao', Icons.backup_outlined, const CloudDataScreen()),
    _tile('Phiếu chờ đồng bộ', 'Kiểm tra giao dịch chưa gửi', Icons.cloud_upload_outlined, const PendingSyncScreen()),
    _tile('Sổ thiết bị (trước đây)', 'Dữ liệu đời cũ, không dùng để nhập bán mới', Icons.history, const HomeScreen()),
    Card(child: ListTile(
      leading: _iconBox(Icons.phone_iphone),
      title: const Text('Cài lên iPhone'),
      subtitle: const Text('Safari → Chia sẻ → Thêm vào màn hình chính → Mở dưới dạng ứng dụng web.'),
      trailing: const Icon(Icons.info_outline),
      onTap: () => showDialog<void>(context: context, builder: (_) => AlertDialog(
        title: const Text('Cài FamilyApp'),
        content: const Text('Mở FamilyApp trong Safari. Chọn Chia sẻ, Thêm vào màn hình chính và bật Mở dưới dạng ứng dụng web nếu có. Hai người đăng nhập bằng tài khoản riêng, cùng hộ gia đình. Không xóa dữ liệu trang web khi cập nhật.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng'))],
      )),
    )),
    const Padding(padding: EdgeInsets.all(12), child: Text('FamilyApp v0.1.14', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey))),
  ]);

  @override
  Widget build(BuildContext context) {
    final body = switch (tab) {0 => _overview(), 1 => _orders(), 2 => _inventory(), _ => _more()};
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: const Row(children: [
          BrandLogo(size: 40), SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('TÂM AN', style: TextStyle(fontSize: 19, letterSpacing: 1, fontWeight: FontWeight.w800)),
            Text('Hải sản gia đình · v0.1.14', style: TextStyle(fontSize: 11, color: Color(0xff6b817c)), overflow: TextOverflow.ellipsis),
          ])),
        ]),
        actions: [
          if (linked) const InboxButton(),
          IconButton(tooltip: 'Tài khoản', icon: const Icon(Icons.account_circle_outlined), onPressed: () => showFamilyAccount(context)),
        ],
      ),
      body: SafeArea(top: false, bottom: false, child: ListView(
        key: ValueKey(tab),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (updateVersion != null) Card(child: ListTile(
                leading: const Icon(Icons.system_update_alt, color: _green),
                title: Text('Có bản mới: $updateVersion'),
                subtitle: const Text('Chỉ cập nhật khi đã hoàn tất hoặc lưu phiếu.'),
                trailing: TextButton(onPressed: reloadApp, child: const Text('Tải lại')),
              )),
              body,
            ],
          ))),
        ],
      )),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab, onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Tổng quan'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Phiếu'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'Kho'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Thêm'),
        ],
      ),
    );
  }
}

Widget _heading(String label) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Text(label, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _ink)),
);
Widget _iconBox(IconData icon) => Container(
  width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xffe7f2ee), borderRadius: BorderRadius.circular(13)),
  child: Icon(icon, color: _green),
);

class _SyncCard extends StatelessWidget {
  const _SyncCard({super.key, required this.userId, required this.householdId,
    required this.onOpen, required this.onRefresh, required this.refreshing});
  final String userId, householdId;
  final VoidCallback onOpen, onRefresh;
  final bool refreshing;
  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: Store.instance.changes.stream,
    builder: (_, __) => FutureBuilder<List<PendingOperation>>(
      future: Store.instance.pendingOperations(uid: userId, householdId: householdId),
      builder: (_, snap) {
        final pending = snap.data;
        return Card(margin: EdgeInsets.zero, child: ListTile(
          leading: Icon(snap.hasError || (pending?.isNotEmpty ?? false) ? Icons.cloud_upload_outlined : Icons.cloud_outlined, color: _green),
          title: Text(snap.hasError ? 'Chưa đọc được hàng đợi' : pending == null ? 'Đang kiểm tra phiếu' :
            pending.isEmpty ? 'Không có phiếu mới chờ gửi' : '${pending.length} thao tác chờ đồng bộ', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Trạng thái trên thiết bị này'),
          trailing: IconButton(tooltip: 'Đồng bộ', onPressed: refreshing ? null : onRefresh,
            icon: refreshing ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync)),
          onTap: onOpen,
        ));
      },
    ),
  );
}

Stream<_Snapshot> _stream(String hid, String collection) => FirebaseFirestore.instance
  .collection('households').doc(hid).collection(collection).snapshots(includeMetadataChanges: true);
Widget _streamError() => const Card(child: ListTile(
  leading: Icon(Icons.cloud_off_outlined), title: Text('Chưa tải được sổ chung'),
  subtitle: Text('Kiểm tra mạng và quyền truy cập. Số liệu chưa xác định, không coi là 0.'),
));
Widget _cacheNotice(_Snapshot data) => data.metadata.isFromCache || data.metadata.hasPendingWrites
  ? const Padding(padding: EdgeInsets.only(top: 6), child: Text('Dữ liệu đệm / chưa xác nhận máy chủ', style: TextStyle(fontSize: 12, color: Color(0xffa86a12))))
  : const SizedBox.shrink();

class _OverviewData extends StatefulWidget {
  const _OverviewData({super.key, required this.householdId, required this.onOrders, required this.onSales, required this.onBalances, required this.onStock});
  final String householdId;
  final VoidCallback onOrders, onSales, onBalances, onStock;
  @override
  State<_OverviewData> createState() => _OverviewDataState();
}
class _OverviewDataState extends State<_OverviewData> {
  late final documents = _stream(widget.householdId, 'documents');
  late final balances = _stream(widget.householdId, 'balances');
  late final orders = _stream(widget.householdId, 'orders');
  late final stock = _stream(widget.householdId, 'stock');
  DateTime? _date(dynamic stamp) => stamp is Timestamp ? stamp.toDate().toLocal() : null;
  Timer? _clock;
  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) { if (mounted) setState(() {}); });
  }
  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    StreamBuilder<_Snapshot>(stream: documents, builder: (_, snap) {
      if (snap.hasError) return _streamError();
      if (!snap.hasData) return const LinearProgressIndicator();
      final data = snap.data!;
      final values = summarizeToday(data.docs.map((d) => d.data()), DateTime.now(), _date);
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('DOANH THU THUẦN HÔM NAY', style: TextStyle(color: Color(0xffd4eee6), fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 9),
          Text(data.metadata.isFromCache && data.docs.isEmpty ? '—' : _vnd(values.revenue),
            style: const TextStyle(color: Colors.white, fontSize: 29, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Wrap(spacing: 24, runSpacing: 12, children: [
            _heroMetric('Lợi nhuận tạm tính', data.metadata.isFromCache && data.docs.isEmpty ? '—' : _vnd(values.profit)),
            _heroMetric('Chi phí trong ngày', data.metadata.isFromCache && data.docs.isEmpty ? '—' : _vnd(values.expenses)),
          ]),
          if (data.metadata.isFromCache || data.metadata.hasPendingWrites)
            const Padding(padding: EdgeInsets.only(top: 10), child: Text('Chưa xác nhận số liệu mới nhất từ máy chủ', style: TextStyle(color: Color(0xffe1f4ef), fontSize: 12))),
        ]),
      );
    }),
    const SizedBox(height: 12),
    StreamBuilder<_Snapshot>(stream: balances, builder: (_, snap) {
      if (snap.hasError) return _streamError();
      if (!snap.hasData) return const LinearProgressIndicator();
      final data = snap.data!;
      var receive = 0, pay = 0;
      for (final doc in data.docs) {
        if (doc.id.startsWith('customer_')) receive += amount(doc.data()['balanceVnd']);
        if (doc.id.startsWith('supplier_')) pay += amount(doc.data()['balanceVnd']);
      }
      final unknown = data.metadata.isFromCache && data.docs.isEmpty;
      return Card(child: InkWell(borderRadius: BorderRadius.circular(20), onTap: widget.onBalances,
        child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Công nợ hiện tại', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _metric('Khách còn nợ', unknown ? '—' : _vnd(receive))),
            const SizedBox(width: 8),
            Expanded(child: _metric('Nợ nhà cung cấp', unknown ? '—' : _vnd(pay))),
          ]),
          _cacheNotice(data),
        ])),
      ));
    }),
    StreamBuilder<_Snapshot>(stream: stock, builder: (_, snap) {
      if (snap.hasError) return _streamError();
      if (!snap.hasData) return const LinearProgressIndicator();
      final data = snap.data!;
      final available = data.docs.where((d) => amount(d.data()['qtyMilli']) > 0).length;
      final value = data.docs.fold<int>(0, (sum, d) => sum + amount(d.data()['valueVnd']));
      final unknown = data.metadata.isFromCache && data.docs.isEmpty;
      return Card(child: ListTile(
        leading: _iconBox(Icons.inventory_2_outlined),
        title: const Text('Giá trị tồn kho', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(unknown ? 'Chưa có số liệu máy chủ' : '$available mặt hàng còn tồn${data.metadata.isFromCache ? ' · dữ liệu đệm' : ''}'),
        trailing: Text(unknown ? '—' : _vnd(value), style: const TextStyle(fontWeight: FontWeight.w800, color: _green)),
        onTap: widget.onStock,
      ));
    }),
    StreamBuilder<_Snapshot>(stream: orders, builder: (_, snap) {
      if (snap.hasError) return _streamError();
      if (!snap.hasData) return const LinearProgressIndicator();
      final data = snap.data!;
      final pending = data.docs.where((d) => d.data()['status'] == 'pending');
      final purchase = pending.where((d) => d.data()['kind'] == 'purchase').length;
      final sale = pending.where((d) => d.data()['kind'] == 'sale').length;
      final now = DateTime.now();
      final overdue = pending.where((d) {
        final row = d.data();
        final time = _date(row['scheduledAt']);
        return row['kind'] == 'sale' && time != null && time.isBefore(now);
      }).length;
      final imported = data.docs.where((d) {
        final row = d.data();
        final at = _date(row['confirmedAt']);
        return row['kind'] == 'purchase' && row['status'] == 'confirmed' && at != null && DateUtils.isSameDay(at,now);
      }).length;
      final delivered = data.docs.where((d) {
        final row = d.data();
        final at = _date(row['confirmedAt']);
        return row['kind'] == 'sale' && row['status'] == 'confirmed' && at != null && DateUtils.isSameDay(at,now);
      }).length;
      final unknown = data.metadata.isFromCache && data.docs.isEmpty;
      return Column(children: [
        Card(child: ListTile(
          leading: _iconBox(Icons.move_to_inbox_outlined),
          title: const Text('Phiếu nhập', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(unknown ? 'Chưa có số liệu máy chủ' : '$imported phiếu nhập hôm nay${purchase>0 ? ' · $purchase phiếu cũ chưa ghi' : ''}${data.metadata.isFromCache ? ' · dữ liệu đệm' : ''}'),
          trailing: const Icon(Icons.chevron_right), onTap: widget.onOrders,
        )),
        Card(child: ListTile(
          leading: _iconBox(Icons.local_shipping_outlined),
          title: const Text('Đơn bán & giao hàng', style: TextStyle(fontWeight:FontWeight.w800)),
          subtitle: Text(unknown ? 'Chưa có số liệu máy chủ' : '$sale chưa giao · $overdue quá hẹn · $delivered đã giao hôm nay${data.metadata.isFromCache ? ' · dữ liệu đệm' : ''}'),
          trailing: const Icon(Icons.chevron_right), onTap: widget.onSales,
        )),
      ]);
    }),
  ]);
  Widget _heroMetric(String name, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(name, style: const TextStyle(color: Color(0xffd4eee6), fontSize: 12)),
    const SizedBox(height: 4),
    Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
  ]);
  Widget _metric(String name, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(name, style: const TextStyle(color: Color(0xff637873), fontSize: 12)),
    const SizedBox(height: 4),
    Text(value, style: const TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 17)),
  ]);
}

class _InventoryData extends StatefulWidget {
  const _InventoryData({super.key, required this.householdId});
  final String householdId;
  @override
  State<_InventoryData> createState() => _InventoryDataState();
}
class _InventoryDataState extends State<_InventoryData> {
  late final products = _stream(widget.householdId, 'products');
  late final stock = _stream(widget.householdId, 'stock');
  String query = '';
  bool onlyAvailable = true;
  @override
  Widget build(BuildContext context) => StreamBuilder<_Snapshot>(stream: products, builder: (_, ps) {
    if (ps.hasError) return _streamError();
    if (!ps.hasData) return const LinearProgressIndicator();
    return StreamBuilder<_Snapshot>(stream: stock, builder: (_, ss) {
      if (ss.hasError) return _streamError();
      if (!ss.hasData) return const LinearProgressIndicator();
      final inv = ss.data!;
      final catalog = ps.data!;
      if ((inv.metadata.isFromCache && inv.docs.isEmpty) || (catalog.metadata.isFromCache && catalog.docs.isEmpty)) return _streamError();
      final byId = {for (final doc in inv.docs) doc.id: doc.data()};
      final rows = catalog.docs.where((d) {
        final count = amount(byId[d.id]?['qtyMilli']);
        return (!onlyAvailable || count > 0) &&
          '${d.data()['name'] ?? ''}'.toLowerCase().contains(query.toLowerCase().trim());
      }).toList()..sort((a,b) => '${a.data()['name']}'.compareTo('${b.data()['name']}'));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Tồn kho chung', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          TextField(onChanged: (value) => setState(() => query = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm hải sản')),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: onlyAvailable, title: const Text('Chỉ hiện hàng còn tồn'), onChanged: (value) => setState(() => onlyAvailable = value)),
          _cacheNotice(inv), _cacheNotice(catalog),
        ]))),
        if (rows.isEmpty) const Card(child: ListTile(title: Text('Không có hàng phù hợp'))),
        for (final doc in rows) Card(child: ListTile(
          leading: _iconBox(Icons.set_meal_outlined),
          title: Text('${doc.data()['name'] ?? doc.id}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('Giá bán: ${_vnd(amount(doc.data()['retailVnd']))} / ${doc.data()['baseUnit'] ?? 'đv'}'),
          trailing: Text('${_quantity(amount(byId[doc.id]?['qtyMilli']))} ${doc.data()['baseUnit'] ?? 'đv'}', style: const TextStyle(fontWeight: FontWeight.w800, color: _green)),
        )),
      ]);
    });
  });
}
