import 'v2_screen.dart';
import 'customer_search.dart';
import 'brand_logo.dart';
import 'master_data_screen.dart';
import 'balance_screen.dart';
import 'order_management_screen.dart';
import 'delivery_planner_screen.dart';
import 'expense_management_screen.dart';
import 'pending_sync_screen.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'cloud_sync.dart';
import 'logic.dart';
import 'models.dart';
import 'reminders.dart';
import 'store.dart';

final _currency = NumberFormat.decimalPattern('vi_VN');
String vnd(int n) => '${_currency.format(n)} đ';
String qtyText(int milli) => (milli / 1000).toStringAsFixed(milli % 1000 == 0 ? 0 : 3);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override State<HomeScreen> createState() => _HomeState();
}
class _HomeState extends State<HomeScreen> {
  int tab = 0;
  List<Entry> entries = [];
  bool busy = false;
  String customerQuery = '';
  @override void initState() { super.initState(); reload(); Store.instance.changes.stream.listen((_) { if (mounted) reload(); }); }
  Future<void> reload() async { final data = await Store.instance.all(); if (mounted) setState(() => entries = data); }
  Future<void> showInput(String type) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => EntryEditor(type: type, entries: entries)));
    if (ok == true) reload();
  }
  Future<void> openMasterData(int initialTab) async {
    await Navigator.push(context, MaterialPageRoute(
        builder: (_) => MasterDataScreen(initialTab: initialTab)));
  }
  @override Widget build(BuildContext context) {
    final pages = [_dashboard(), _products(), _customers(), _transactions(), const DeliveryPlannerScreen()];
    return Scaffold(
      appBar: AppBar(title: Row(children: [const BrandLogo(size: 38), const SizedBox(width: 9), const Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('TÂM AN'), Text('Hải sản gia đình · v0.1.7', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xff71817c)))])]), actions: [IconButton(tooltip: 'Đồng bộ', onPressed: () async {
        try { final count = await CloudSync.instance.sync(); if (context.mounted) _message('Đã đồng bộ $count bản ghi.'); }
        catch (e) { if (context.mounted) _message('Lỗi đồng bộ: $e'); }
      }, icon: const Icon(Icons.sync)), const InboxButton(), IconButton(tooltip: 'Tài khoản', onPressed: _account, icon: const Icon(Icons.account_circle_outlined))]),
      body: pages[tab],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (tab == 0) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const BookkeepingScreen()));
          } else if (tab == 1) {
            openMasterData(0);
          } else if (tab == 2) {
            openMasterData(1);
          } else if (tab == 3) {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const CloudDataScreen()));
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const DeliveryPlannerScreen()));
          }
        },
        icon: const Icon(Icons.add),
        label: Text(['Bán hàng', 'Hải sản trực tuyến', 'Khách trực tuyến', 'Sổ sách', 'Lịch giao'][tab]),
      ),
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (n) => setState(() => tab = n), destinations: const [
        NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Tổng quan'),
        NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Kho'),
        NavigationDestination(icon: Icon(Icons.people_outline), label: 'Khách'),
        NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Sổ sách'),
        NavigationDestination(icon: Icon(Icons.local_shipping_outlined), label: 'Giao hàng'),
      ]),
    );
  }
  void _message(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  Widget _dashboard() {
    final today = Business.stats(entries, day: DateTime.now());
    final all = Business.stats(entries);
    final month = DateTime.now();
    final monthly = entries.where((e) { final d = DateTime.tryParse(e.createdAt)?.toLocal(); return d?.year == month.year && d?.month == month.month; }).toList();
    final ms = Business.stats(monthly);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
      _onlineSummary(),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Quản lý trực tuyến', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Danh mục hải sản, khách hàng, nhà cung cấp, công nợ và phiếu nhập/bán.'),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 680 ? 3 : 2;
              return GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: columns == 2 ? 2.35 : 2.7,
                children: [
                  _onlineAction('Hải sản', Icons.set_meal_outlined, () => openMasterData(0)),
                  _onlineAction('Khách hàng', Icons.people_outline, () => openMasterData(1)),
                  _onlineAction('Nhà cung cấp', Icons.storefront_outlined, () => openMasterData(2)),
                  _onlineAction('Công nợ & thu/trả', Icons.account_balance_wallet_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BalanceScreen()))),
                  _onlineAction('Theo dõi phiếu nhập/xuất', Icons.fact_check_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OrderManagementScreen()))),
                  _onlineAction('Chi phí & lợi nhuận', Icons.query_stats_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpenseManagementScreen()))),
                  _onlineAction('Phiếu chờ đồng bộ', Icons.cloud_upload_outlined, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PendingSyncScreen()))),
                  _onlineAction('Lập phiếu nhập/bán', Icons.add_shopping_cart, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BookkeepingScreen())), primary: true),
                ],
              );
            }),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xff087f72), Color(0xff16a38d)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(24)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('HÔM NAY · ${DateFormat('dd/MM/yyyy').format(DateTime.now())}', style: const TextStyle(color: Color(0xffd5f4e9), fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10), Text('${_greeting(DateTime.now())} 👋', style: const TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4), const Text('Cùng xem tình hình kinh doanh hôm nay', style: TextStyle(color: Color(0xffe1f7f0), fontSize: 13)),
        const SizedBox(height: 18), const Text('DOANH THU HÔM NAY', style: TextStyle(color: Color(0xffc8eee2), letterSpacing: 1, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4), Text(vnd(today.revenue), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
      ])),
      const SizedBox(height: 24),
      _sectionTitle('Báo cáo offline trên thiết bị này', 'Không đồng bộ'),
      _tile('Lợi nhuận tạm tính', vnd(today.profit), Icons.trending_up, tint: const Color(0xffe3f5ec)),
      _tile('Chi phí', vnd(today.expenses), Icons.payments_outlined, tint: const Color(0xfffff1df)),
      const SizedBox(height: 14),
      _sectionTitle('Tổng hợp', 'Tháng này'),
      _tile('Lợi nhuận tháng này', vnd(ms.profit), Icons.calendar_month, tint: const Color(0xffe8eefc)),
      _tile('Khách hàng còn nợ', vnd(all.receivable), Icons.account_balance_wallet_outlined, tint: const Color(0xffffe9e8)),
      _tile('Giá trị tồn kho ước tính', vnd(all.stockValue), Icons.inventory_2_outlined, tint: const Color(0xffe5f2f4)),
      const SizedBox(height: 8),
      FilledButton.tonal(onPressed: () => Navigator.push(context,MaterialPageRoute(builder: (_)=>const CloudDataScreen())), child: const Text('Mở sổ chứng từ trực tuyến')),
      OutlinedButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpenseManagementScreen())), child: const Text('Chi phí & lợi nhuận')),
    ]);
  }

  String _greeting(DateTime now) {
    if (now.hour < 11) return 'Chào buổi sáng';
    if (now.hour < 14) return 'Chào buổi trưa';
    if (now.hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  Widget _onlineAction(String label, IconData icon, VoidCallback onTap,
      {bool primary = false}) => Card(
        margin: EdgeInsets.zero,
        color: primary ? const Color(0xffe5f4ef) : Colors.white,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              Icon(icon, color: const Color(0xff087f72), size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.15))),
              const Icon(Icons.chevron_right, size: 18, color: Color(0xff71817c)),
            ]),
          ),
        ),
      );

  Widget _onlineSummary() {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return Card(child: ListTile(
        leading: const Icon(Icons.cloud_off_outlined),
        title: const Text('Chưa đăng nhập sổ trực tuyến'),
        subtitle: const Text('Đăng nhập bằng biểu tượng tài khoản ở góc trên để xem số liệu chung của gia đình.'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _account,
      ));
    }
    return StreamBuilder(
      stream: FirebaseFirestore.instance
          .collection('households')
          .doc(CloudSync.instance.householdId)
          .collection('documents')
          .snapshots(),
      builder: (context, docs) {
        if (docs.hasError) {
          final permissionDenied = '${docs.error}'.contains('permission-denied');
          return Card(color: const Color(0xfffff3e8), child: ListTile(
            leading: const Icon(Icons.cloud_off_outlined, color: Color(0xffa85b13)),
            title: const Text('Chưa tải được số liệu trực tuyến'),
            subtitle: Text(permissionDenied
                ? 'Tài khoản chưa có quyền đọc sổ của gia đình. Kiểm tra thành viên và Rules Firestore.'
                : 'Kiểm tra kết nối mạng rồi thử tải lại.'),
            trailing: IconButton(tooltip: 'Thử lại', onPressed: () => setState(() {}), icon: const Icon(Icons.refresh)),
          ));
        }
        if (!docs.hasData) return const LinearProgressIndicator();
        final today = DateTime.now();
        var revenue = 0;
        var profit = 0;
        var todayExpenses = 0;
        for (final doc in docs.data!.docs) {
          final row = doc.data();
          if (row['status'] != 'posted') continue;
          if (row['kind'] == 'expense') {
            final amount = (row['amountVnd'] as num?)?.toInt() ?? 0;
            final key = '${row['periodKey'] ?? ''}';
            if (row['periodType'] == 'day' && key == DateFormat('yyyy-MM-dd').format(today)) {
              todayExpenses += amount;
            } else if (row['periodType'] == 'month' && key == DateFormat('yyyy-MM').format(today)) {
              todayExpenses += (amount / DateTime(today.year, today.month + 1, 0).day).round();
            }
            continue;
          }
          final stamp = row['createdAt'];
          final date = stamp is Timestamp ? stamp.toDate().toLocal() : null;
          if (date == null || date.year != today.year || date.month != today.month || date.day != today.day) continue;
          final summary = row['summary'] as Map?;
          final lines = (row['lines'] as List?) ?? const [];
          if (row['kind'] == 'sale') {
            final gross = (summary?['grossVnd'] as num?)?.toInt() ?? lines.fold<int>(0, (sum, line) => sum + (((line as Map)['total'] as num?)?.toInt() ?? 0));
            final net = gross - ((row['discountVnd'] as num?)?.toInt() ?? 0);
            final cogs = lines.fold<int>(0, (sum, line) => sum + (((line as Map)['cogsVnd'] as num?)?.toInt() ?? 0));
            revenue += net;
            profit += net - cogs;
          } else if (row['kind'] == 'saleReturn') {
            revenue -= (row['refundVnd'] as num?)?.toInt() ?? 0;
            profit -= (row['refundVnd'] as num?)?.toInt() ?? 0;
            profit += (row['cogsReversedVnd'] as num?)?.toInt() ?? 0;
          } else if (row['kind'] == 'purchaseReturn') {
            profit += (row['profitAdjustmentVnd'] as num?)?.toInt() ?? 0;
          }
        }
        profit -= todayExpenses;
        return StreamBuilder(
          stream: FirebaseFirestore.instance
              .collection('households')
              .doc(CloudSync.instance.householdId)
              .collection('balances')
              .snapshots(),
          builder: (context, balances) {
            var customerDebt = 0;
            var supplierDebt = 0;
            for (final doc in balances.data?.docs ?? const []) {
              final amount = (doc.data()['balanceVnd'] as num?)?.toInt() ?? 0;
              if (doc.id.startsWith('customer_')) customerDebt += amount;
              if (doc.id.startsWith('supplier_')) supplierDebt += amount;
            }
            return Card(
              color: const Color(0xffe4f4ee),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('SỔ TRỰC TUYẾN HÔM NAY', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .4)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 20, runSpacing: 8, children: [
                    _onlineMetric('Bán thuần', revenue),
                    _onlineMetric('Chi phí', todayExpenses),
                    _onlineMetric('Lợi nhuận tạm tính', profit),
                    _onlineMetric('Khách còn nợ', customerDebt),
                    _onlineMetric('Nợ nhà cung cấp', supplierDebt),
                  ]),
                  if (balances.hasError) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Chưa tải được số dư công nợ. Thử làm mới màn hình.')),
                ]),
              ),
            );
          },
        );
      },
    );
  }

  Widget _onlineMetric(String title, int amount) => SizedBox(
        width: 180,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 12, color: Color(0xff5e7770))),
          const SizedBox(height: 2),
          Text(vnd(amount), style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
  Widget _sectionTitle(String title, String hint) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xff183b36))), const Spacer(), Text(hint, style: const TextStyle(fontSize: 12, color: Color(0xff7a8d87), fontWeight: FontWeight.w600))]));
  Widget _tile(String title, String value, IconData icon, {Color tint = const Color(0xffe3f5ec)}) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5), child: ListTile(contentPadding: EdgeInsets.zero, leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 21)), title: Text(title, style: const TextStyle(fontSize: 13, color: Color(0xff71817c))), subtitle: Padding(padding: const EdgeInsets.only(top: 3), child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xff183b36)))))));
  Widget _products() {
    final products = entries.where((e) => e.kind == 'product');
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: ListTile(leading: const Icon(Icons.cloud_outlined), title: const Text('Danh mục dùng cho phiếu trực tuyến'), subtitle: const Text('Mở danh mục hải sản của hộ gia đình để nạp danh sách Quỳnh Lưu hoặc thêm mặt hàng.'), trailing: const Icon(Icons.arrow_forward), onTap: () => openMasterData(0))),
      for (final e in products) Card(child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5), leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xffe3f5ec), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.set_meal, color: Color(0xff087f72))), title: Text('${e.data['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('Đơn vị: ${e.data['unit']} • Tồn: ${qtyText(Business.stockMilli(e.id, entries))}'),
      trailing: Text(vnd(Business.currentUnitCost(e.id, entries)), style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xff087f72))),
    ))]);
  }
  Widget _customers() {
    final customers = entries.where((e) => e.kind=='customer' && CustomerSearch.matches('${e.data['name']??''}', '${e.data['phone']??''}', customerQuery)).toList();
    customers.sort((a,b) => '${a.data['name']??''}'.compareTo('${b.data['name']??''}'));
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), child: Card(child: ListTile(leading: const Icon(Icons.cloud_outlined), title: const Text('Khách hàng dùng cho bán hàng trực tuyến'), subtitle: const Text('Thêm khách ở danh sách của hộ gia đình để chọn trong phiếu bán.'), trailing: const Icon(Icons.arrow_forward), onTap: () => openMasterData(1)))),
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm tên hoặc số điện thoại'),
        onChanged: (value) => setState(() => customerQuery=value),
      )),
      Expanded(child: customers.isEmpty ? const Center(child: Text('Không tìm thấy khách hàng')) : ListView.builder(
        itemCount: customers.length,
        itemBuilder: (ctx,i) { final e=customers[i]; return ListTile(
          leading: const Icon(Icons.person_outline), title: Text('${e.data['name']}'),
          subtitle: Text('${e.data['phone']} • ${e.data['address']}'),
          trailing: Text(vnd(Business.customerDebt(e.id, entries)))); },
      )),
    ]);
  }
  Widget _transactions() => ListView(children: [
    Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 8, children: [
      OutlinedButton(onPressed: ()=>Navigator.push(context,MaterialPageRoute(builder: (_)=>const CloudDataScreen())), child: const Text('Phiếu bán/nhập nhiều dòng')),
      OutlinedButton(onPressed: ()=>Navigator.push(context,MaterialPageRoute(builder: (_)=>const CloudDataScreen())), child: const Text('Sổ chung')),
      OutlinedButton(onPressed: ()=>Navigator.push(context,MaterialPageRoute(builder: (_)=>const CloudDataScreen())), child: const Text('Giao dịch trực tuyến')),
      OutlinedButton(onPressed: ()=>Navigator.push(context,MaterialPageRoute(builder: (_)=>const ExpenseManagementScreen())), child: const Text('Chi phí & lợi nhuận')),
    ])),
    for (final e in entries.where((e) => ['purchase','sale','payment','expense'].contains(e.kind))) ListTile(
      leading: Icon({'purchase':Icons.move_to_inbox,'sale':Icons.shopping_bag,'payment':Icons.payments,'expense':Icons.money_off}[e.kind]),
      title: Text({'purchase':'Nhập hàng','sale':'Bán hàng','payment':'Thu tiền','expense':'Chi phí'}[e.kind]!),
      subtitle: Text('${e.data['note'] ?? ''} • ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(e.createdAt).toLocal())}'),
      trailing: Text(vnd(e.kind == 'purchase' || e.kind == 'sale' ? lineTotal(money(e.data['unitPrice']), quantity(e.data['qtyMilli'])) : money(e.data['amount']))),
    )
  ]);
  Future<void> _account() async {
    final email = TextEditingController(), password = TextEditingController();
    final prefs = SharedPreferencesAsync();
    email.text = await prefs.getString('familyapp.saved_email') ?? '';
    password.text = await prefs.getString('familyapp.saved_password') ?? '';
    var remember = email.text.isNotEmpty && password.text.isNotEmpty;
    var obscure = true;
    var signingIn = false;
    var signedInUser = CloudSync.instance.currentUser;
    var signedInHousehold = CloudSync.instance.householdId;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(title: const Text('Đồng bộ gia đình'), content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (signedInUser != null) ...[
          Text('Đã đăng nhập: ${signedInUser!.email ?? signedInUser!.uid}'),
          Text(signedInHousehold == null
              ? 'Tài khoản chưa được liên kết với hộ gia đình.'
              : 'Mã hộ gia đình: $signedInHousehold'),
        ] else ...[
          Text(CloudSync.instance.ready
              ? (CloudSync.instance.sessionRestoreError == null
                  ? 'Đăng nhập tài khoản đã được quản trị viên cấp quyền.'
                  : 'Firebase đã kết nối, nhưng chưa khôi phục được phiên đăng nhập cũ. Hãy đăng nhập lại.\n${CloudSync.instance.sessionRestoreError}')
              : 'Firebase chưa khởi tạo được. Ứng dụng vẫn dùng offline được.\n${CloudSync.instance.initializationError ?? 'Chưa có thông tin lỗi; hãy tải lại ứng dụng.'}',
            style: TextStyle(
              color: CloudSync.instance.ready ? null : Theme.of(context).colorScheme.error,
              fontSize: 13,
            ),
          ),
          TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
          TextField(controller: password, obscureText: obscure, decoration: InputDecoration(labelText: 'Mật khẩu', suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setDialogState(() => obscure = !obscure)))),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: remember, onChanged: (value) => setDialogState(() => remember = value ?? false), title: const Text('Ghi nhớ email và mật khẩu'), subtitle: const Text('Chỉ lưu trên thiết bị/trình duyệt này.'), controlAffinity: ListTileControlAffinity.leading),
        ],
      ]), actions: [TextButton(onPressed: signingIn ? null : () => Navigator.pop(dialogContext), child: const Text('Đóng')),
        if (signedInUser != null)
          TextButton(onPressed: signingIn ? null : () async {
            setDialogState(() => signingIn = true);
            try {
              await CloudSync.instance.logout();
              setDialogState(() {
                signedInUser = null;
                signedInHousehold = null;
                signingIn = false;
              });
            } catch (e) {
              setDialogState(() => signingIn = false);
              if (mounted) _message('Không đăng xuất được: $e');
            }
          }, child: Text(signingIn ? 'Đang đăng xuất…' : 'Đăng xuất'))
        else
        FilledButton(onPressed: signingIn ? null : () async {
          setDialogState(() => signingIn = true);
          try {
            await CloudSync.instance.login(email.text.trim(), password.text);
            if (remember) {
              await prefs.setString('familyapp.saved_email', email.text.trim());
              await prefs.setString('familyapp.saved_password', password.text);
            } else {
              await prefs.remove('familyapp.saved_email');
              await prefs.remove('familyapp.saved_password');
            }
            setDialogState(() {
              signedInUser = CloudSync.instance.currentUser;
              signedInHousehold = CloudSync.instance.householdId;
              signingIn = false;
            });
            if (signedInHousehold != null && dialogContext.mounted) {
              Navigator.pop(dialogContext);
              if (mounted) _message('Đã đăng nhập và đồng bộ.');
            }
          } catch(e) {
            setDialogState(() => signingIn = false);
            if (mounted) _message('$e');
          }
        }, child: Text(signingIn ? 'Đang đăng nhập…' : 'Đăng nhập')),
      ])));
    email.dispose(); password.dispose();
    if (mounted) setState(() {});
  }
}

class EntryEditor extends StatefulWidget {
  final String type;
  final List<Entry> entries;
  const EntryEditor({super.key, required this.type, required this.entries});
  @override State<EntryEditor> createState() => _EntryEditorState();
}
class _EntryEditorState extends State<EntryEditor> {
  final name = TextEditingController(), unit = TextEditingController(text: 'kg'), phone = TextEditingController(), address = TextEditingController(), work = TextEditingController(), price = TextEditingController(), qty = TextEditingController(text: '1'), amount = TextEditingController(), note = TextEditingController();
  String gender = 'Khác'; String? productId, customerId;
  DateTime deliveryDate = DateTime.now().add(const Duration(hours: 3));
  int remindHours = 2;
  @override void dispose() { for (final c in [name,unit,phone,address,work,price,qty,amount,note]) { c.dispose(); } super.dispose(); }
  int? parseMoney(String v) => int.tryParse(v.replaceAll('.', '').replaceAll(',', '').trim());
  int? parseQty(String v) { final n = double.tryParse(v.replaceAll(',', '.')); return n == null ? null : (n * 1000).round(); }
  @override Widget build(BuildContext context) {
    final t = widget.type;
    final products = widget.entries.where((e)=>e.kind=='product').toList();
    final customers = widget.entries.where((e)=>e.kind=='customer').toList();
    final fields = <Widget>[];
    Widget field(TextEditingController c, String title, {bool numeric = false}) => TextField(controller: c, keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text, decoration: InputDecoration(labelText: title, border: const OutlineInputBorder()));
    if(t=='product') { fields.addAll([field(name,'Tên hải sản'),field(unit,'Đơn vị cơ sở, ví dụ kg')]); }
    if(t=='customer') { fields.addAll([field(name,'Tên khách'), DropdownButtonFormField<String>(value: gender, items: ['Nam','Nữ','Khác'].map((e)=>DropdownMenuItem(value:e,child:Text(e))).toList(), onChanged:(v)=>setState(()=>gender=v??'Khác'), decoration: const InputDecoration(labelText:'Giới tính')),field(phone,'Số điện thoại'),field(address,'Địa chỉ'),field(work,'Nơi làm việc')]); }
    if(['purchase','sale'].contains(t)) {
      fields.add(DropdownButtonFormField<String>(value: productId, isExpanded: true, decoration: const InputDecoration(labelText:'Mặt hàng'), items: products.map((p)=>DropdownMenuItem(value:p.id,child:Text('${p.data['name']} (${p.data['unit']})'))).toList(), onChanged:(v)=>setState(()=>productId=v)));
      if(t=='sale') fields.add(_customerDropdown(customers));
      fields.addAll([field(qty,'Số lượng',numeric:true),field(price,'Đơn giá VND/đơn vị',numeric:true),field(note,'Ghi chú')]);
    }
    if(t=='payment') fields.addAll([_customerDropdown(customers),field(amount,'Số tiền khách trả (VND)',numeric:true),field(note,'Ghi chú')]);
    if(t=='expense') fields.addAll([field(name,'Loại chi phí'),field(amount,'Số tiền (VND)',numeric:true),field(note,'Ghi chú')]);
    if(t=='delivery') fields.addAll([_customerDropdown(customers),field(note,'Thông tin giao hàng'),ListTile(title: const Text('Thời gian giao'), subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(deliveryDate)), trailing: const Icon(Icons.event), onTap: () async {
      final d = await showDatePicker(context:context, firstDate:DateTime.now().subtract(const Duration(days:1)), lastDate:DateTime(2100), initialDate:deliveryDate);
      if(d==null || !context.mounted) return;
      final h=await showTimePicker(context:context,initialTime:TimeOfDay.fromDateTime(deliveryDate));
      if(h!=null) setState(()=>deliveryDate=DateTime(d.year,d.month,d.day,h.hour,h.minute));
    }), DropdownButtonFormField<int>(value:remindHours,items:[1,2,3,4,6,12,24].map((n)=>DropdownMenuItem(value:n,child:Text('$n giờ'))).toList(),onChanged:(n)=>setState(()=>remindHours=n??2),decoration:const InputDecoration(labelText:'Nhắc trước'))]);
    return Scaffold(appBar: AppBar(title: Text({'product':'Thêm hải sản','customer':'Thêm khách hàng','purchase':'Nhập hàng','sale':'Bán hàng','payment':'Thu tiền','expense':'Chi phí','delivery':'Lịch giao hàng'}[t] ?? t)),body: ListView(padding:const EdgeInsets.all(16),children:[...fields.expand((w)=>[w,const SizedBox(height:14)]),FilledButton(onPressed:save,child:const Text('Lưu'))]));
  }
  Widget _customerDropdown(List<Entry> customers) => DropdownButtonFormField<String>(value:customerId,isExpanded:true,decoration:const InputDecoration(labelText:'Khách hàng'),items:customers.map((c)=>DropdownMenuItem(value:c.id,child:Text('${c.data['name']}'))).toList(),onChanged:(v)=>setState(()=>customerId=v));
  Future<void> save() async {
    try {
      final t=widget.type;
      if (['sale','purchase','payment'].contains(t)) throw StateError('Chức năng cũ đã khóa; sử dụng Sổ chung phiên bản 0.2 để tránh sai số liệu.');
      final data=<String,dynamic>{};
      if(t=='product') {
        if(name.text.trim().isEmpty || unit.text.trim().isEmpty) throw Exception('Nhập tên hàng và đơn vị.');
        data.addAll({'name':name.text.trim(),'unit':unit.text.trim()});
      } else if(t=='customer') {
        if(name.text.trim().isEmpty) throw Exception('Nhập tên khách.');
        data.addAll({'name':name.text.trim(),'gender':gender,'phone':phone.text.trim(),'address':address.text.trim(),'work':work.text.trim()});
      } else if(t=='purchase' || t=='sale') {
        final q=parseQty(qty.text), p=parseMoney(price.text);
        if(productId==null || q==null || q<=0 || p==null || p<0) throw Exception('Chọn hàng, số lượng và đơn giá hợp lệ.');
        if(t=='sale' && customerId==null) throw Exception('Chọn khách hàng.');
        if(t=='sale' && Business.stockMilli(productId!,widget.entries)<q) throw Exception('Không đủ tồn kho.');
        data.addAll({'productId':productId,'customerId':customerId,'qtyMilli':q,'unitPrice':p,'note':note.text.trim()});
        if(t=='sale') data['cogs']=lineTotal(Business.currentUnitCost(productId!,widget.entries),q);
      } else if(t=='payment' || t=='expense') {
        final a=parseMoney(amount.text);
        if(a==null || a<=0) throw Exception('Số tiền phải lớn hơn 0.');
        if(t=='payment' && customerId==null) throw Exception('Chọn khách hàng.');
        if(t=='payment' && a>Business.customerDebt(customerId!,widget.entries)) throw Exception('Số tiền vượt công nợ hiện tại.');
        data.addAll({'amount':a,'customerId':customerId,'name':name.text.trim(),'note':note.text.trim()});
      } else if(t=='delivery') {
        if(customerId==null || note.text.trim().isEmpty) throw Exception('Chọn khách và nhập nội dung giao.');
        data.addAll({'customerId':customerId,'note':note.text.trim(),'scheduledAt':deliveryDate.toIso8601String(),'remindHours':remindHours,'status':'pending'});
      }
      final now=DateTime.now().toUtc().toIso8601String();
      final id = const Uuid().v4();
      await Store.instance.put(Entry(id,t,now,data));
      if(t=='delivery') {
        try { await Reminders.instance.schedule(id,deliveryDate,remindHours,note.text.trim()); }
        catch (_) { /* Lịch vẫn lưu dù thiết bị từ chối thông báo. */ }
      }
      if (!mounted) return;
      Navigator.pop(context,true);
    } catch(e) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e'))); }
  }
}


