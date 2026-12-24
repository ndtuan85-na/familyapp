import 'ledger_screen.dart';
import 'expense_management_screen.dart';
import 'customer_search.dart';
import 'price_backup_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'v2_api.dart';
import 'backup_export.dart';
import 'cloud_sync.dart';
import 'master_data_screen.dart';
import 'balance_screen.dart';
import 'order_management_screen.dart';
import 'package:intl/intl.dart';
import 'store.dart';
import 'order_amount.dart';
import 'sale_stock.dart';
import 'phone_contacts_screen.dart';

class BookkeepingScreen extends StatefulWidget {
  const BookkeepingScreen({super.key, required this.initialKind});
  final String initialKind;
  @override
  State<BookkeepingScreen> createState() => _BookkeepingState();
}

class _BookkeepingState extends State<BookkeepingScreen> {
  late final String kind = widget.initialKind == 'purchase' ? 'purchase' : 'sale';
  bool showAdjustments = false;
  bool showDeliveryNote = false;
  final deliveryNote = TextEditingController();
  String? partyId;
  Map<String, String>? newCustomer;
  bool busy = false;
  String? _formOwner, _formHousehold;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _historySub;
  StreamSubscription<void>? _cacheSub;
  StreamSubscription<QuerySnapshot<Map<String,dynamic>>>? _stockSub;
  Map<String,int>? _liveStock;
  bool _stockFromCache = true;
  Map<String,int> get _stockQuantities => _liveStock ?? _cachedStock;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _productsStream, _customersStream, _suppliersStream;
  List<_MasterRecord> _cachedProducts = [];
  List<_MasterRecord> _cachedCustomers = [];
  List<_MasterRecord> _cachedSuppliers = [];
  Map<String, int> _cachedStock = {};
  bool _cacheLoaded = false;
  bool _loadingCache = false;
  final Set<String> _previouslyPurchased = {};
  final Map<String, int> _customerPurchases = {};
  final Map<String, int> _customerLastSale = {};
  late DateTime scheduledAt = kind == 'purchase' ? DateTime.now() : DateTime.now().add(const Duration(hours:1));
  String operationKey = const Uuid().v4();
  final lines = <LineDraft>[LineDraft()];
  final paid = TextEditingController(text: '0'),
      fee = TextEditingController(text: '0'),
      discount = TextEditingController(text: '0');
  @override
  void initState() {
    super.initState();
    _formOwner = CloudSync.instance.currentUser?.uid;
    _formHousehold = CloudSync.instance.householdId;
    _refreshLocalCache();
    _cacheSub =
        Store.instance.changes.stream.listen((_) => _refreshLocalCache());
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return;
    }
    _productsStream = FamilyApi.collection('products').snapshots();
    if(kind=='sale') {
      _stockSub=FamilyApi.collection('stock').snapshots(includeMetadataChanges:true).listen((snapshot) {
        if(!mounted) return;
        setState(() {
          _stockFromCache=snapshot.metadata.isFromCache;
          // A server-confirmed empty snapshot is authoritative; never revive old stock.
          if(!snapshot.metadata.isFromCache||snapshot.docs.isNotEmpty) {
            _liveStock={for(final d in snapshot.docs)d.id:(d.data()['qtyMilli'] as num?)?.toInt()??0};
          }
        });
      },onError:(_){if(mounted)setState(()=>_stockFromCache=true);});
    }

    _customersStream = FamilyApi.collection('customers').snapshots();
    _suppliersStream = FamilyApi.collection('suppliers').snapshots();
    _historySub =
        FamilyApi.collection('documents').snapshots().listen((snapshot) {
      final purchased = <String>{};
      final customerPurchases = <String, int>{};
      final customerLastSale = <String, int>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['status'] != 'posted') continue;
        if (data['kind'] == 'purchase') {
          for (final raw in (data['lines'] as List? ?? const [])) {
            if (raw is Map && raw['productId'] is String)
              purchased.add(raw['productId'] as String);
          }
        } else if (data['kind'] == 'sale') {
          final customer = '${data['counterpartyId'] ?? ''}';
          if (customer.isNotEmpty) {
            customerPurchases[customer] =
                (customerPurchases[customer] ?? 0) + 1;
            final ts = data['createdAt'];
            final millis = ts is Timestamp ? ts.millisecondsSinceEpoch : 0;
            if (millis > (customerLastSale[customer] ?? 0))
              customerLastSale[customer] = millis;
          }
        }
      }
      if (mounted)
        setState(() {
          _previouslyPurchased
            ..clear()
            ..addAll(purchased);
          _customerPurchases
            ..clear()
            ..addAll(customerPurchases);
          _customerLastSale
            ..clear()
            ..addAll(customerLastSale);
        });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    deliveryNote.dispose();
    paid.dispose();
    fee.dispose();
    discount.dispose();
    _historySub?.cancel();
    _cacheSub?.cancel();
    _stockSub?.cancel();
    for (final l in lines) l.dispose();
    super.dispose();
  }

  Future<void> _refreshLocalCache() async {
    final hid = CloudSync.instance.householdId;
    if (hid == null || _loadingCache) return;
    _loadingCache = true;
    try {
      final results = await Future.wait([
        Store.instance.cachedMaster(hid, 'products'),
        Store.instance.cachedMaster(hid, 'customers'),
        Store.instance.cachedMaster(hid, 'suppliers'),
        Store.instance.cachedMaster(hid, 'stock'),
        Store.instance.cachedMaster(hid, 'documents'),
      ]);
      if (!mounted) return;
      final purchased = <String>{};
      final customerPurchases = <String, int>{};
      final customerLastSale = <String, int>{};
      for (final document in results[4]) {
        if (document['status'] != 'posted') continue;
        if (document['kind'] == 'purchase') {
          for (final raw in (document['lines'] as List? ?? const [])) {
            if (raw is Map && raw['productId'] is String)
              purchased.add(raw['productId'] as String);
          }
        } else if (document['kind'] == 'sale') {
          final customerId = '${document['counterpartyId'] ?? ''}';
          if (customerId.isNotEmpty) {
            customerPurchases[customerId] =
                (customerPurchases[customerId] ?? 0) + 1;
            final date = DateTime.tryParse('${document['createdAt'] ?? ''}');
            if (date != null &&
                date.millisecondsSinceEpoch >
                    (customerLastSale[customerId] ?? 0)) {
              customerLastSale[customerId] = date.millisecondsSinceEpoch;
            }
          }
        }
      }
      setState(() {
        _cachedProducts = results[0].map(_MasterRecord.fromMap).toList();
        _cachedCustomers = results[1].map(_MasterRecord.fromMap).toList();
        _cachedSuppliers = results[2].map(_MasterRecord.fromMap).toList();
        _cachedStock = {
          for (final row in results[3])
            '${row['id']}': (row['qtyMilli'] as num?)?.toInt() ?? 0
        };
        _previouslyPurchased.addAll(purchased);
        _customerPurchases.addAll(customerPurchases);
        _customerLastSale.addAll(customerLastSale);
        _cacheLoaded = true;
      });
    } catch (error, stack) {
      debugPrint('FamilyApp form cache: $error\n$stack');
    } finally {
      _loadingCache = false;
    }
  }

  void message(String x) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(x)));
  }

  Future<void> openMasterData(int initialTab) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => MasterDataScreen(initialTab: initialTab)),
    );
  }

  Map<String, dynamic> _draftLine(LineDraft l) {
    if (l.product == null || l.product!.trim().isEmpty) {
      throw StateError('Bấm Tìm và chọn hải sản trước.');
    }
    final unit = l.unit.text.trim();
    if (unit.isEmpty || unit.length > 30) throw StateError('Nhập đơn vị hợp lệ.');
    final q = parseOrderQuantity(l.qty.text, 'Số lượng');
    final f = parseOrderQuantity(l.factor.text, 'Hệ số');
    orderBaseMilli(q, f);
    if (l.price.text.trim().isEmpty) throw StateError('Nhập đơn giá.');
    final price = parseOrderAmount(l.price.text, 'Đơn giá');
    orderLineTotal(q, price);
    if (l.productData != null) {
      final product = l.productData!;
      final base = product['baseUnit'];
      final units = product['units'];
      final configured = units is Map ? units[unit] : null;
      if ((unit == base && f != 1000) ||
          (unit != base && configured != f && configured != -1)) {
        throw StateError('Đơn vị/hệ số chưa khớp danh mục.');
      }
    }
    return {
      'productId': l.product,
      'unit': unit,
      'quantityMilli': q,
      'factorMilli': f,
      'unitPrice': price,
      if (kind == 'purchase')
        'salePriceVnd': parseOrderAmount(l.salePrice.text, 'Giá bán sau nhập'),
    };
  }

  Map<String,int> _draftDemand() {
    final valid=<Map<String,dynamic>>[];
    for(final l in lines) {
      if(l.product==null)continue;
      try {
        final q=parseOrderQuantity(l.qty.text,'Số lượng');
        final f=parseOrderQuantity(l.factor.text,'Hệ số');
        orderBaseMilli(q,f);
        valid.add({'productId':l.product!, 'quantityMilli':q, 'factorMilli':f});
      } catch(_) { /* Invalid input is caught by _draftError; don't hide valid sibling rows. */ }
    }
    return saleDemandByProduct(valid);
  }
  String? _saleStockError(LineDraft l) {
    if(kind!='sale'||l.product==null)return null;
    try {
      final sum=_draftDemand()[l.product]??0, available=_stockQuantities[l.product]??0;
      return sum>available?'Tổng mặt hàng vượt tồn kho':null;
    } catch(_) {return 'Số lượng vượt giới hạn';}
  }
  String _saleStockLabel(LineDraft l) {
    final base='${l.productData?['baseUnit']??''}';
    try {
      final stock=_stockQuantities[l.product]??0;
      final available=stock<0?0:stock;
      final requested=_draftDemand()[l.product]??0;
      return 'Tồn: ${stockQuantity(available)} $base · Tổng trong đơn: ${stockQuantity(requested)} $base';
    } catch(_) {return 'Số lượng vượt giới hạn';}
  }

  String? _draftError() {
    if (partyId == null && !(kind == 'sale' && newCustomer != null)) {
      return kind == 'purchase' ? 'Hãy chọn nhà cung cấp.' : 'Hãy chọn khách hàng.';
    }
    if (kind == 'purchase' && scheduledAt.isAfter(DateTime.now())) return 'Ngày nhập không được ở tương lai.';
    if (lines.isEmpty || lines.length > 100) return 'Phiếu cần 1–100 mặt hàng.';
    final totals = <int>[];
    final draftRows = <Map<String,dynamic>>[];
    for (var i = 0; i < lines.length; i++) {
      try {
        final row = _draftLine(lines[i]);
        draftRows.add(row);
        totals.add(orderLineTotal(row['quantityMilli'] as int, row['unitPrice'] as int));
      } on StateError catch (e) {
        return 'Mặt hàng ${i + 1}: ${e.message}';
      }
    }
    try {
      if(kind=='sale') {
        final demand=saleDemandByProduct(draftRows);
        requireSaleStock(demand,_stockQuantities,
          name:(id)=>lines.firstWhere((l)=>l.product==id).productName,
          unit:(id)=>'${lines.firstWhere((l)=>l.product==id).productData?['baseUnit']??''}');
      }
      final gross = orderGross(totals);
      final paidAmount = parseOrderAmount(paid.text, 'Tiền đã trả');
      final feeAmount = kind == 'purchase' ? parseOrderAmount(fee.text, 'Chi phí thu mua') : 0;
      final discountAmount = parseOrderAmount(discount.text, 'Giảm giá');
      if (kind == 'purchase' && gross <= 0) return 'Tổng tiền hàng nhập phải lớn hơn 0.';
      if(discountAmount>gross)return 'Giảm giá không được lớn hơn tiền hàng.';
      final due = kind == 'purchase' ? orderGross([gross-discountAmount, feeAmount]) : gross - discountAmount;
      if (due < 0 || paidAmount > due) return 'Tiền thanh toán hoặc giảm giá vượt tổng tiền.';
    } on SaleStockLimit catch(e) {return e.toString().replaceFirst('SALE_STOCK_LIMIT: ','');}
      on StateError catch (e) { return '${e.message}'; }
    return null;
  }

  Future<void> save() async {
    if (busy) return;
    if (_formOwner != CloudSync.instance.currentUser?.uid || _formHousehold != CloudSync.instance.householdId) {
      message('Phiên đăng nhập đã thay đổi. Quay lại và mở phiếu mới.'); return;
    }
    final validation = _draftError();
    if (validation != null) { message(validation); return; }
    setState(() => busy = true);
    try {
      final data = lines.map(_draftLine).toList();
      final payload = <String, dynamic>{
        'idempotencyKey': operationKey,
        'kind': kind,
        if(kind=='purchase') 'receiptMode':'immediate',
        'counterpartyId': partyId,
        if (newCustomer != null && kind == 'sale') ...{
          'newCounterpartyId': '${operationKey}_customer',
          'newCounterparty': newCustomer,
        },
        'lines': data,
        'paidVnd': parseOrderAmount(paid.text, 'Số tiền đã trả'),
        'feeVnd': kind == 'purchase' ? parseOrderAmount(fee.text, 'Chi phí thu mua') : 0,
        'discountVnd': parseOrderAmount(discount.text, 'Giảm giá'),
        'scheduledAt': scheduledAt.toIso8601String(),
        if (kind == 'sale' && deliveryNote.text.trim().isNotEmpty) 'deliveryNote': deliveryNote.text.trim(),
      };
      final synced = await CloudSync.instance
          .queueAndSync('createOrder', payload, id: operationKey);
      // Creating a sale only saves a pending order. Delivery is a distinct
      // action in SalesDeliveryScreen, never part of save().
      message(synced
          ? (kind == 'purchase'
              ? 'Đã lưu phiếu nhập và cập nhật kho: $operationKey'
              : 'Đã lưu đơn. Vào Đơn bán & giao hàng khi khách đã nhận hàng.')
          : 'Đã lưu phiếu trên thiết bị; đang chờ đồng bộ. Mã $operationKey. ${CloudSync.instance.lastSyncError ?? ''}');
      if (mounted) Navigator.pop(context);
    } catch (e, stack) {
      debugPrint('FamilyApp save [$operationKey]: $e\n$stack');
      try {
        final found = await FamilyApi.collection('orders')
            .doc(operationKey)
            .get(const GetOptions(source: Source.server));
        if (found.exists &&
            found.data()?['createdBy'] == FamilyApi.uid &&
            found.data()?['kind'] == kind) {
          message('Máy chủ đã lưu phiếu chờ: $operationKey');
          if (mounted) Navigator.pop(context);
          return;
        }
      } catch (_) {}
      try {
        if (await Store.instance.hasPendingOperation(operationKey)) {
          message('Phiếu đã nằm trong hàng đợi trên thiết bị. '
              'Kiểm tra Phiếu chờ đồng bộ; không tạo phiếu mới. Mã $operationKey.');
          if (mounted) Navigator.pop(context);
          return;
        }
      } catch (_) {
        // Preserve the original error when local storage cannot be read.
      }
      var detail = 'v0.1.16 · $e';
      if (detail.contains('not-found') || detail.contains('NOT_FOUND')) {
        detail =
            'Không tìm thấy dữ liệu cần thiết. Kiểm tra lại danh mục và khách hàng/nhà cung cấp.';
      } else if (detail.contains('permission-denied') ||
          detail.contains('PERMISSION_DENIED')) {
        detail =
            'Tài khoản chưa có quyền hộ gia đình hoặc Firestore Rules chưa được Publish đúng bản.';
      }
      if (mounted) {
        await showDialog<void>(context: context, builder: (dialogContext) =>
          AlertDialog(
            title: const Text('Chưa xác nhận được phiếu'),
            content: SingleChildScrollView(child: SelectableText(
              'Giữ mã giao dịch $operationKey.\n$detail\n'
              'Kiểm tra danh sách phiếu và hàng đợi trước khi tạo lại.')),
            actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Đóng'))],
          ));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _chooseSaleCustomer(List<_MasterRecord> docs) async {
    final ranked = [...docs]..sort((a, b) {
        final count = (_customerPurchases[b.id] ?? 0)
            .compareTo(_customerPurchases[a.id] ?? 0);
        if (count != 0) return count;
        final recent = (_customerLastSale[b.id] ?? 0)
            .compareTo(_customerLastSale[a.id] ?? 0);
        return recent != 0
            ? recent
            : '${a.data['name'] ?? ''}'.compareTo('${b.data['name'] ?? ''}');
      });
    final choice = await showModalBottomSheet<_CustomerChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _OrderCustomerPicker(customers: ranked, counts: _customerPurchases),
    );
    if (!mounted || choice == null) return;
    if (choice.id != null) {
      setState(() {
        partyId = choice.id;
        newCustomer = null;
      });
      return;
    }
    final nameController = TextEditingController(text: choice.query);
    final phoneController = TextEditingController();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Thêm khách mới'),
        content: SingleChildScrollView(child:Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tên khách hàng *')),
          const SizedBox(height: 12),
          TextField(
              controller: phoneController,
              keyboardType: TextInputType.text, maxLength:240,
              decoration: const InputDecoration(
                  labelText: 'Các số điện thoại (tùy chọn)',helperText:'Ngăn cách bằng dấu /')),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                if (name.isEmpty||name.length>120||phoneController.text.length>240) return;
                Navigator.pop(dialogContext,
                    {'name': name, 'phone': contactPhones(phoneController.text).join(' / ')});
              },
              child: const Text('Dùng khách này')),
        ],
      ),
    );
    nameController.dispose();
    phoneController.dispose();
    if (result != null && mounted)
      setState(() {
        newCustomer = result;
        partyId = null;
      });
  }

  Future<void> _choosePhoneContact(List<_MasterRecord> docs) async {
    final chosen=await Navigator.push<Map<String,String>>(context,MaterialPageRoute(builder:(_)=>const PhoneContactsScreen()));
    if(chosen==null||!mounted)return;
    if(_formOwner!=CloudSync.instance.currentUser?.uid||_formHousehold!=CloudSync.instance.householdId)return;
    final key=chosen['phone']??'';
    final matches=key.isEmpty?<_MasterRecord>[]:docs.where((d)=>contactsSharePhone('${d.data['phone']??''}',key)).toList();
    if(matches.isNotEmpty) {
      final existing=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Số điện thoại đã có trong FamilyApp'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Chọn khách đã lưu để tránh tạo trùng.'),
          for(final d in matches)ListTile(title:Text('${d.data['name']??''}'),subtitle:Text('${d.data['phone']??''}'),onTap:()=>Navigator.pop(ctx,d.id)),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Quay lại'))],
      ));
      if(existing!=null&&mounted)setState((){partyId=existing;newCustomer=null;});
      return;
    }
    if(mounted)setState((){newCustomer=chosen;partyId=null;});
  }

  Future<void> _chooseProduct(List<_MasterRecord> docs, int index) async {
    final line = lines[index];
    final selected = await showModalBottomSheet<_MasterRecord>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductPicker(products: docs, kind: kind),
    );
    if (selected == null || !mounted || !lines.contains(line)) return;
    final data = selected.data;
    setState(() {
      line.product = selected.id;
      line.productData = Map<String, dynamic>.from(data);
      line.productName = '${data['name'] ?? 'Mặt hàng đã chọn'}';
      line.unit.text = '${data['baseUnit'] ?? 'kg'}';
      line.factor.text = '1';
      final retail = (data['retailVnd'] as num?)?.round() ?? 0;
      if (kind == 'sale')
        line.price.text = '$retail';
      else {
        final lastPurchase = (data['lastPurchaseVnd'] as num?)?.round() ?? 0;
        line.price.text = '$lastPurchase';
        line.salePrice.text = '$retail';
        line.editSalePrice = retail <= 0;
      }
    });
  }

  Widget _unitFields(LineDraft line) {
    final product = line.productData;
    if (product == null) return const SizedBox.shrink();
    final base = '${product['baseUnit'] ?? 'kg'}';
    final raw = product['units'];
    final units = <String, int>{base: 1000};
    if (raw is Map) {
      for (final item in raw.entries) {
        final key = item.key;
        final value = item.value;
        if (key is String && key.isNotEmpty && key != base && value is num && value.isFinite &&
            (value == -1 || (value > 0 && value == value.round()))) {
          units[key] = value.toInt();
        }
      }
    }
    final selected = units.containsKey(line.unit.text) ? line.unit.text : base;
    final factor = units[selected]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (units.length > 1)
        DropdownButtonFormField<String>(
          key: ValueKey(line.product), value: selected, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Đơn vị giao dịch'),
          items: units.keys.map((unit) => DropdownMenuItem(value: unit, child: Text(unit))).toList(),
          onChanged: (unit) {
            if (unit == null || unit == selected) return;
            setState(() {
              line.unit.text = unit;
              final configured = units[unit]!;
              line.factor.text = configured == -1 ? '' : (configured / 1000).toStringAsFixed(configured % 1000 == 0 ? 0 : 3);
              // A prior price per kg must never silently become price per crate.
              if (unit != base) {
                line.price.clear();
              } else {
                final amount = product[kind == 'purchase' ? 'lastPurchaseVnd' : 'retailVnd'];
                line.price.text = '${(amount as num?)?.round() ?? 0}';
              }
            });
          },
        )
      else
        Text('Đơn vị: $base', style: const TextStyle(fontWeight: FontWeight.w600)),
      if (factor == -1) ...[
        const SizedBox(height: 10),
        TextField(controller: line.factor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: '$base thực tế / 1 $selected', helperText: 'Nhập hệ số thực tế bắt buộc')),
      ] else if (selected != base)
        Padding(padding: const EdgeInsets.only(top: 5), child: Text('1 $selected = ${factor / 1000} $base')),
    ]);
  }

  Future<void> _pickSchedule() async {
    final date = await showDatePicker(
        context: context,
        initialDate: scheduledAt,
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 365 * 5)));
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(scheduledAt));
    if (time == null) return;
    setState(() => scheduledAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  int _amountValue(TextEditingController controller) {
    try {
      return parseOrderAmount(controller.text, 'Số tiền');
    } on StateError {
      return 0;
    }
  }

  int _estimatedGross() {
    try {
      return orderGross(lines.map((line) {
        try {
          return orderLineTotal(parseOrderQuantity(line.qty.text, 'Số lượng'), _amountValue(line.price));
        } on StateError {
          return 0;
        }
      }));
    } on StateError { return 0; }
  }

  String _formatVnd(int value) =>
      '${NumberFormat.decimalPattern('vi_VN').format(value)} đ';

  @override
  Widget build(BuildContext context) {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return const CloudAccessRequiredScreen();
    }
    final goodsTotal = _estimatedGross();
    final paidAmount = _amountValue(paid);
    final feeAmount = kind == 'purchase' ? _amountValue(fee) : 0;
    final discountAmount = _amountValue(discount);
    final dueBeforePayment = kind == 'purchase'
        ? goodsTotal - discountAmount + feeAmount
        : (goodsTotal - discountAmount).clamp(0, goodsTotal);
    final remaining = dueBeforePayment - paidAmount;
    final paymentInvalid =
        remaining < 0 || (discountAmount > goodsTotal);
    return Scaffold(
        appBar: AppBar(title: Text(kind == 'purchase' ? 'Nhập hàng' : 'Bán hàng')),
        body: SafeArea(top: false, bottom: false, child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 752),
          child: AbsorbPointer(absorbing: busy, child: ListView(padding: const EdgeInsets.all(16), children: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: kind == 'sale' ? _customersStream : _suppliersStream,
              builder: (ctx, s) {
                final remote = s.data?.docs;
                final docs = remote != null && (remote.isNotEmpty || s.data?.metadata.isFromCache == false)
                    ? remote.map((d) => _MasterRecord(d.id, d.data())).toList()
                    : kind == 'sale'
                        ? _cachedCustomers
                        : _cachedSuppliers;
                if (remote == null && !_cacheLoaded) {
                  return const LinearProgressIndicator();
                }
                final selected = docs.where((d) => d.id == partyId).toList();
                if (kind == 'sale') {
                  final caption = newCustomer != null
                      ? 'Khách mới: ${newCustomer!['name']} · ${newCustomer!['phone']??''}'
                      : selected.isEmpty
                          ? 'Tìm khách đã mua hoặc thêm khách mới'
                          : '${selected.first.data['name']} · ${selected.first.data['phone'] ?? ''}';
                  return Column(children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_search_outlined),
                      label: Text(caption, overflow: TextOverflow.ellipsis),
                      onPressed: () => _chooseSaleCustomer(docs),
                    ),
                    TextButton.icon(icon:const Icon(Icons.contacts_outlined),label:const Text('Chọn từ danh bạ điện thoại'),
                      onPressed:()=>_choosePhoneContact(docs)),

                    if (s.hasError || remote == null)
                      const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                              'Đang dùng danh sách đã lưu trên thiết bị.')),
                  ]);
                }
                return Column(children: [
                  SizedBox(width:double.infinity,child:OutlinedButton.icon(
                    icon:const Icon(Icons.storefront_outlined),
                    label:Text(selected.isEmpty?'Tìm nhà cung cấp':'${selected.first.data['name']}',overflow:TextOverflow.ellipsis),
                    onPressed:() async {
                      final id=await chooseCustomer(context,[for(final d in docs){'id':d.id,'name':'${d.data['name']??d.id}','phone':'${d.data['phone']??''}'}],title:'Chọn nhà cung cấp');
                      if(id!=null&&mounted)setState(()=>partyId=id);
                    },
                  )),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                          onPressed: () => openMasterData(2),
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                          label: const Text('Thêm nhà cung cấp')),
                    ),
                  if (s.hasError || remote == null)
                    const Align(
                        alignment: Alignment.centerLeft,
                        child:
                            Text('Đang dùng danh sách đã lưu trên thiết bị.')),
                ]);
              }),
          const SizedBox(height: 12),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: Text(
                      kind == 'purchase' ? 'Ngày nhập hàng' : 'Hẹn giao hàng'),
                  subtitle: Text(
                      DateFormat('dd/MM/yyyy · HH:mm').format(scheduledAt)),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: _pickSchedule)),
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(kind=='purchase'
            ? 'Lưu phiếu nhập sẽ ghi kho và công nợ khi đồng bộ thành công.'
            : 'Tồn kho và công nợ chỉ cập nhật khi xác nhận đã giao; đơn chờ chưa giữ hàng.', style: const TextStyle(fontSize:12))),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _productsStream,
              builder: (ctx, s) {
                final remote = s.data?.docs;
                final docs = remote != null && (remote.isNotEmpty || s.data?.metadata.isFromCache == false)
                    ? remote.map((d) => _MasterRecord(d.id, d.data())).toList()
                    : _cachedProducts;
                if (remote == null && !_cacheLoaded)
                  return const LinearProgressIndicator();
                if (docs.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          const Icon(Icons.set_meal_outlined, size: 36),
                          const SizedBox(height: 8),
                          const Text(
                              'Hộ gia đình chưa có danh mục hải sản. Nạp danh mục Quỳnh Lưu hoặc thêm mặt hàng trong mục Danh mục & đối tác.'),
                          const SizedBox(height: 8),
                          FilledButton.tonalIcon(
                              onPressed: () => openMasterData(0),
                              icon: const Icon(Icons.playlist_add),
                              label: const Text('Mở danh mục hải sản')),
                        ],
                      ),
                    ),
                  );
                }
                return Builder(
                  builder: (context) {
                    final quantities = _stockQuantities;
                    final selectableDocs = kind == 'sale'
                        ? docs
                            .where((d) =>
                                _previouslyPurchased.contains(d.id) &&
                                (quantities[d.id] ?? 0) > 0)
                            .toList()
                        : docs;
                    return Column(children: [
                      for (int i = 0; i < lines.length; i++)
                        Card(
                            key: ObjectKey(lines[i]),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(children: [
                                  Row(children: [
                                    Text('Mặt hàng ${i + 1}'),
                                    const Spacer(),
                                    IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: lines.length == 1
                                            ? null
                                            : () => setState(() =>
                                                lines.removeAt(i).dispose()))
                                  ]),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.search),
                                    label: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          lines[i].product == null
                                              ? 'Tìm và chọn hải sản'
                                              : (docs.any((d) =>
                                                      d.id == lines[i].product)
                                                  ? '${docs.firstWhere((d) => d.id == lines[i].product).data['name']}'
                                                  : lines[i].productName),
                                          overflow: TextOverflow.ellipsis,
                                        )),
                                    onPressed: selectableDocs.isEmpty
                                        ? null
                                        : () =>
                                            _chooseProduct(selectableDocs, i),
                                  ),
                                  if (lines[i].product == null)
                                    Text('Bắt buộc chọn mặt hàng', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                                  if (kind == 'sale')
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                              'Chỉ hiện mặt hàng đã nhập và còn tồn.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall)),
                                    ),
                                  const SizedBox(height: 12),
                                  if (lines[i].product != null) ...[
                                  _unitFields(lines[i]),
                                  if(kind=='sale') Padding(padding:const EdgeInsets.only(top:6),child:Align(alignment:Alignment.centerLeft,
                                    child:Text(_saleStockLabel(lines[i]),style:TextStyle(color:_saleStockError(lines[i])==null?Theme.of(context).colorScheme.primary:Theme.of(context).colorScheme.error,fontWeight:FontWeight.w600)))),
                                  const SizedBox(height: 12),
                                  LayoutBuilder(builder: (context, constraints) {
                                    final fields = [
                                      TextField(
                                        controller: lines[i].qty,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(labelText: 'Số lượng',errorText:_saleStockError(lines[i])),
                                      ),
                                      TextField(
                                        controller: lines[i].price,
                                        keyboardType: TextInputType.number,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(labelText: kind == 'purchase' ? 'Giá nhập (đ)' : 'Giá bán (đ)'),
                                      ),
                                    ];
                                    if (constraints.maxWidth < 275) {
                                      return Column(children: [fields[0], const SizedBox(height: 10), fields[1]]);
                                    }
                                    return Row(children: [Expanded(flex: 2, child: fields[0]), const SizedBox(width: 10), Expanded(flex: 3, child: fields[1])]);
                                  }),
                                  if (kind == 'purchase') ...[
                                    const SizedBox(height: 10),
                                    if (!lines[i].editSalePrice)
                                      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                                        icon: const Icon(Icons.edit_outlined, size: 17),
                                        label: Text('Giá bán hiện tại: ${_formatVnd(_amountValue(lines[i].salePrice))}'),
                                        onPressed: () => setState(() => lines[i].editSalePrice = true),
                                      ))
                                    else TextField(
                                      controller: lines[i].salePrice,
                                      onChanged: (_) => setState(() {}),
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Giá bán lẻ sau nhập (đ / đơn vị chuẩn)', helperText: '0: giữ giá hiện tại'),
                                    ),
                                  ],
                                  ],
                                ]))),
                      if (kind == 'sale' &&
                          selectableDocs.isEmpty &&
                          (_liveStock != null || _cacheLoaded))
                        const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text(
                                'Chưa có hải sản nào vừa được nhập và còn tồn.')),
                      if (s.hasError ||
                          remote == null ||
                          (kind=='sale' && _stockFromCache))
                        const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                                'Đang dùng danh mục và tồn kho đã lưu trên thiết bị.')),
                      FilledButton.tonalIcon(
                          onPressed: lines.length >= 100 ? null : () =>
                              setState(() => lines.add(LineDraft())),
                          icon: const Icon(Icons.add),
                          label: const Text('Thêm dòng mặt hàng'))
                    ]);
                  },
                );
              }),
          const SizedBox(height: 12),
          const SizedBox(height: 6),
          const Text('Thanh toán', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
              controller: paid,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: kind == 'sale' ? 'Khách đã trả (đ)' : 'Đã trả nhà cung cấp (đ)')),
          Wrap(spacing: 8, children: [
            TextButton(onPressed: () => setState(() => paid.text = '0'), child: const Text('Chưa trả / thu')),
            TextButton(onPressed: () => setState(() => paid.text = '${dueBeforePayment.toInt()}'), child: const Text('Thanh toán đủ')),
          ]),
          TextButton.icon(
            onPressed: () => setState(() => showAdjustments = !showAdjustments),
            icon: Icon(showAdjustments ? Icons.expand_less : Icons.expand_more),
            label: Text(kind == 'purchase' ? 'Giảm giá & phí nhà cung cấp' : 'Giảm giá (nếu có)'),
          ),
          if (kind == 'purchase' && (showAdjustments || fee.text != '0')) ...[
            const SizedBox(height: 8),
            TextField(controller: fee, keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Phí trả nhà cung cấp (đ)',helperText:'Không gồm tiền trả bên vận chuyển')),
          ],
          if (showAdjustments || discount.text != '0') ...[
            const SizedBox(height: 8),
            TextField(controller: discount, keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Giảm giá (đ)')),
          ],
          OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const ExpenseManagementScreen(startWithAdd:true))),
            icon:const Icon(Icons.local_shipping_outlined),label:const Text('Chi phí gửi xe / hao phí khác')),
          const Text('Ghi riêng khoản trả bên ngoài; không cộng vào nợ nhà cung cấp.',style:TextStyle(fontSize:12)),
          const SizedBox(height: 12),
          if (kind == 'sale') ...[
            TextButton.icon(
              onPressed: () => setState(() => showDeliveryNote = !showDeliveryNote),
              icon: Icon(showDeliveryNote ? Icons.expand_less : Icons.note_add_outlined),
              label: const Text('Ghi chú giao hàng (tùy chọn)'),
            ),
            if (showDeliveryNote || deliveryNote.text.isNotEmpty)
              TextField(controller: deliveryNote, maxLength: 500, maxLines: 2,
                decoration: const InputDecoration(labelText:'Ghi chú giao hàng',hintText:'Địa điểm, giờ nhận, lưu ý')),
          ],
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(kind == 'sale' ? 'TÓM TẮT ĐƠN BÁN' : 'TÓM TẮT ĐƠN NHẬP',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _estimateRow('Tiền hàng', _formatVnd(goodsTotal)),
                  if (kind == 'purchase' && feeAmount > 0)
                    _estimateRow('Phí nhà cung cấp', _formatVnd(feeAmount)),
                  if (discountAmount > 0)
                    _estimateRow('Giảm giá', '- ${_formatVnd(discountAmount)}'),
                  _estimateRow(
                      kind == 'sale' ? 'Khách đã trả' : 'Đã trả nhà cung cấp',
                      _formatVnd(paidAmount)),
                  const Divider(),
                  _estimateRow(
                    remaining >= 0
                        ? kind == 'sale'
                            ? 'Khách còn nợ'
                            : 'Còn phải trả nhà cung cấp'
                        : 'Tiền trả vượt số phải thanh toán',
                    _formatVnd(remaining.abs()),
                    emphasized: true,
                    color: paymentInvalid
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                  if (paymentInvalid)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        discountAmount > goodsTotal
                            ? 'Giảm giá không được lớn hơn tiền hàng.'
                            : 'Tiền đã trả/thu đang vượt số phải thanh toán.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),

          const SizedBox(height: 16),
        ]))))),
        bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom>0 ? null : SafeArea(
          top: false,
          child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 752),
            child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('Tổng phải thanh toán', style: TextStyle(fontSize: 12))),
                Flexible(child: Text(_formatVnd(dueBeforePayment.toInt()), textAlign: TextAlign.end, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
              ]),
              if(_draftError()!=null) Text(_draftError()!,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.error,fontSize:12)),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy || paymentInvalid || _draftError() != null ? null : save,
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                label: Text(busy ? 'Đang lưu…' : kind == 'purchase' ? 'Lưu phiếu nhập' : 'Lưu đơn hàng'),
              ),
            ]),
          ))),
        ));
  }

  Widget _estimateRow(String label, String value,
          {bool emphasized = false, Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontWeight:
                          emphasized ? FontWeight.w800 : FontWeight.w400,
                      color: color))),
          Text(value,
              style: TextStyle(
                  fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
                  color: color)),
        ]),
      );
}

class LineDraft {
  String? product;
  Map<String, dynamic>? productData;
  String productName = 'Mặt hàng đã chọn';
  bool editSalePrice = true;
  final unit = TextEditingController(text: 'kg'),
      qty = TextEditingController(text: '1'),
      factor = TextEditingController(text: '1'),
      price = TextEditingController(text: '0'),
      salePrice = TextEditingController(text: '0');
  void dispose() {
    unit.dispose();
    qty.dispose();
    factor.dispose();
    price.dispose();
    salePrice.dispose();
  }
}

class _MasterRecord {
  final String id;
  final Map<String, dynamic> data;
  const _MasterRecord(this.id, this.data);
  factory _MasterRecord.fromMap(Map<String, dynamic> row) =>
      _MasterRecord('${row['id']}', Map<String, dynamic>.from(row));
}

class _CustomerChoice {
  final String? id;
  final String query;
  const _CustomerChoice.existing(this.id) : query = '';
  const _CustomerChoice.newCustomer(this.query) : id = null;
}

class _OrderCustomerPicker extends StatefulWidget {
  final List<_MasterRecord> customers;
  final Map<String, int> counts;
  const _OrderCustomerPicker({required this.customers, required this.counts});
  @override
  State<_OrderCustomerPicker> createState() => _OrderCustomerPickerState();
}

class _OrderCustomerPickerState extends State<_OrderCustomerPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final matches = widget.customers
        .where((d) => CustomerSearch.matches(
              '${d.data['name'] ?? ''}',
              '${d.data['phone'] ?? ''}',
              query,
            ))
        .toList();
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.fromLTRB(
          16, 4, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
          height: (MediaQuery.sizeOf(context).height-MediaQuery.viewInsetsOf(context).bottom).clamp(0.0,double.infinity).toDouble()*.72,
          child: Column(children: [
            Text('Chọn khách đã mua',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
                autofocus: true,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Tìm gần đúng theo tên hoặc điện thoại')),
            const SizedBox(height: 8),
            Expanded(
                child: ListView(children: [
              for (final customer in matches)
                ListTile(
                  leading:
                      const CircleAvatar(child: Icon(Icons.person_outline)),
                  title: Text('${customer.data['name'] ?? ''}'),
                  subtitle: Text(
                      '${customer.data['phone'] ?? 'Chưa có số điện thoại'}  ·  ${widget.counts[customer.id] ?? 0} lần mua'),
                  onTap: () => Navigator.pop(
                      context, _CustomerChoice.existing(customer.id)),
                ),
              if (query.trim().isNotEmpty)
                ListTile(
                  leading:
                      const CircleAvatar(child: Icon(Icons.person_add_alt_1)),
                  title: Text('Thêm khách mới “${query.trim()}”'),
                  subtitle:
                      const Text('Thông tin khách sẽ được lưu cùng phiếu bán'),
                  onTap: () => Navigator.pop(
                      context, _CustomerChoice.newCustomer(query.trim())),
                ),
              if (matches.isEmpty && query.trim().isEmpty)
                const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                        'Chưa có khách hàng. Nhập tên bên trên để thêm khách mới.')),
            ])),
          ])),
    ));
  }
}

class _ProductPicker extends StatefulWidget {
  final List<_MasterRecord> products;
  final String kind;
  const _ProductPicker({required this.products, required this.kind});
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final matches = widget.products
        .where(
            (d) => CustomerSearch.matches('${d.data['name'] ?? ''}', '', query))
        .toList()
      ..sort((a, b) =>
          '${a.data['name'] ?? ''}'.compareTo('${b.data['name'] ?? ''}'));
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.fromLTRB(
          16, 4, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
          height: (MediaQuery.sizeOf(context).height-MediaQuery.viewInsetsOf(context).bottom).clamp(0.0,double.infinity).toDouble()*.75,
          child: Column(children: [
            Text('Tìm hải sản', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
                autofocus: true,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Gõ một phần tên hải sản')),
            const SizedBox(height: 8),
            Expanded(
                child: matches.isEmpty
                    ? const Center(child: Text('Không tìm thấy mặt hàng.'))
                    : ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final doc = matches[index], data = doc.data;
                          final unit = '${data['baseUnit'] ?? 'kg'}';
                          final buy =
                              (data['lastPurchaseVnd'] as num?)?.round() ?? 0;
                          final retail =
                              (data['retailVnd'] as num?)?.round() ?? 0;
                          final wholesale =
                              (data['wholesaleVnd'] as num?)?.round() ?? 0;
                          return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                title: Text('${data['name'] ?? ''}'),
                                subtitle: Text(widget.kind == 'purchase'
                                    ? '$unit  ·  Giá nhập gần nhất: ${NumberFormat('#,##0', 'vi_VN').format(buy)} đ  ·  Giá bán lẻ: ${NumberFormat('#,##0', 'vi_VN').format(retail)} đ'
                                    : '$unit  ·  Bán lẻ: ${NumberFormat('#,##0', 'vi_VN').format(retail)} đ  ·  Bán sỉ: ${NumberFormat('#,##0', 'vi_VN').format(wholesale)} đ'),
                                onTap: () => Navigator.pop(context, doc),
                              ));
                        },
                      )),
          ])),
    ));
  }
}

class CloudAccessRequiredScreen extends StatelessWidget {
  const CloudAccessRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final configured = CloudSync.instance.ready;
    final message = configured
        ? 'Bạn chưa đăng nhập tài khoản gia đình. Quay lại trang chủ, chọn biểu tượng tài khoản và đăng nhập tài khoản đã được cấp quyền.'
        : 'Bản web chưa được cấu hình Firebase. Cần kết nối Firebase và cấp tài khoản gia đình trước khi tạo phiếu trực tuyến.';
    return Scaffold(
      appBar: AppBar(title: const Text('Sổ bán hàng và nhập hàng')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 48),
            const SizedBox(height: 16),
            const Text('Chưa thể mở sổ trực tuyến',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Quay lại'),
            ),
          ]),
        ),
      ),
    );
  }
}

class CloudDataScreen extends StatelessWidget {
  const CloudDataScreen({super.key});
  @override
  Widget build(BuildContext context) {
    if (!CloudSync.instance.ready || CloudSync.instance.householdId == null) {
      return const CloudAccessRequiredScreen();
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Sổ chứng từ và sao lưu')),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    icon: const Icon(Icons.call_received),
                    label: const Text('Nhập hàng'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const BookkeepingScreen(initialKind: 'purchase')))),
                FilledButton.icon(
                    icon: const Icon(Icons.call_made),
                    label: const Text('Bán hàng'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const BookkeepingScreen(initialKind: 'sale')))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.move_to_inbox_outlined),
                    label: const Text('Phiếu nhập'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const OrderManagementScreen(initialKind: 'purchase')))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: const Text('Đơn bán & giao hàng'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const OrderManagementScreen(initialKind: 'sale')))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.people_alt_outlined),
                    label: const Text('Khách hàng & nhà cung cấp'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const MasterDataScreen()))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('Công nợ & thu/trả tiền'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BalanceScreen()))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.receipt_long),
                    label: const Text('Sổ phiếu / hoàn hàng'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const LedgerScreen()))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.price_change_outlined),
                    label: const Text('Bảng giá'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PriceListScreen()))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.restore_page_outlined),
                    label: const Text('Kiểm tra bản sao lưu'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BackupInspectionScreen()))),
                OutlinedButton.icon(
                    icon: const Icon(Icons.backup),
                    label: const Text('Xuất sao lưu JSON'),
                    onPressed: () async {
                      try {
                        final json = await FamilyApi.exportJson();
                        await exportBackupJson(json);
                      } catch (e) {
                        if (context.mounted)
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text('$e')));
                      }
                    })
              ])),
          const Text(
              'Bản sao lưu chỉ để xuất/kiểm tra. Khôi phục cần xác minh để tránh ghi đè dữ liệu chung.'),
          Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FamilyApi.collection('documents')
                      .orderBy('createdAt', descending: true)
                      .limit(100)
                      .snapshots(),
                  builder: (context, s) {
                    if (s.hasError) return Text('Lỗi: ${s.error}');
                    if (!s.hasData)
                      return const Center(child: CircularProgressIndicator());
                    return ListView(
                        children: s.data!.docs.map((d) {
                      final p = d.data();
                      return ListTile(
                          title: Text('${p['kind']} • ${d.id}'),
                          subtitle: Text('Khách/NCC: ${p['counterpartyId']}'),
                          trailing: Text(
                              '${(p['summary'] as Map?)?['grossVnd'] ?? 0} đ'));
                    }).toList());
                  }))
        ]));
  }
}
