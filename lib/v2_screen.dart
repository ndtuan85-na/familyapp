import 'quick_product_form.dart';
import 'quick_supplier_form.dart';
import 'product_catalog_identity.dart';
import 'money_input.dart';
import 'field_caption.dart';
import 'ledger_screen.dart';
import 'expense_management_screen.dart';
import 'customer_search.dart';
import 'preorder_logic.dart';
import 'customer_group_picker.dart';
import 'customer_group_catalog.dart';
import 'suggestion_history.dart';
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
  const BookkeepingScreen({super.key, required this.initialKind,this.editOrderId,this.editData}):assert(editOrderId==null||(initialKind=='sale'&&editData!=null));
  final String initialKind;
  final String? editOrderId;
  final Map<String,dynamic>? editData;
  @override
  State<BookkeepingScreen> createState() => _BookkeepingState();
}

class _BookkeepingState extends State<BookkeepingScreen> {
  late final String kind = widget.initialKind == 'purchase' ? 'purchase' : 'sale';
  bool get editing=>widget.editOrderId!=null;
  int editRevision=0;
  bool showAdjustments = false;
  bool showDeliveryNote = false;
  final deliveryNote = TextEditingController();
  String? partyId;
  Map<String,String>? _selectedSupplier;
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
  SuggestionHistory _history = SuggestionHistory.fromRows([], (_) => 0);
  bool _historyFromServer = false;
  Set<String> get _previouslyPurchased => _history.purchased;
  int _historyMillis(dynamic value) => value is Timestamp
      ? value.millisecondsSinceEpoch
      : DateTime.tryParse('$value')?.millisecondsSinceEpoch ?? 0;
  late DateTime scheduledAt = kind == 'purchase' ? DateTime.now() : DateTime.now().add(const Duration(hours:1));
  String operationKey = const Uuid().v4();
  final lines = <LineDraft>[LineDraft()];
  final paid = MoneyController(text: '0'),
      fee = MoneyController(text: '0'),
      discount = MoneyController(text: '0'),
      surcharge = MoneyController(text: '0');
  @override
  void initState() {
    super.initState();
    _formOwner = CloudSync.instance.currentUser?.uid;
    _formHousehold = CloudSync.instance.householdId;
    if(editing){
      final data=widget.editData!;
      final order=data['order'] as Map<String,dynamic>;
      final products=data['products'] as Map<String,Map<String,dynamic>>;
      editRevision=(order['revision'] as num?)?.toInt()??0;
      partyId=order['counterpartyId'] as String?;
      final date=order['scheduledAt'];
      if(date is Timestamp)scheduledAt=date.toDate().toLocal();
      paid.setAmount(order['paidVnd']??0);
      discount.setAmount(order['discountVnd']??0);
      surcharge.setAmount(order['surchargeVnd']??0);
      showAdjustments=discount.text!='0'||surcharge.text!='0';
      deliveryNote.text='${order['deliveryNote']??''}';
      showDeliveryNote=deliveryNote.text.isNotEmpty;
      for(final l in lines)l.dispose();
      lines.clear();
      for(final raw in (order['lines'] as List).cast<Map>()){
        final l=LineDraft();
        l.product=raw['productId'] as String;
        l.productName='${raw['productName']??l.product}';
        l.productData=products[l.product];
        l.unit.text='${raw['unit']??'kg'}';
        l.qty.text=((raw['quantityMilli'] as num)/1000).toStringAsFixed(3);
        l.factor.text=((raw['factorMilli'] as num)/1000).toStringAsFixed(3);
        l.price.text=moneyText(raw['unitPrice']??0);
        l.note.text='${raw['note']??''}'; l.wholesale=raw['priceTier']=='wholesale'; l.manualPrice=true;
        lines.add(l);
      }
      if(lines.isEmpty)lines.add(LineDraft());
    }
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
            _liveStock={for(final d in snapshot.docs)d.id:FamilyApi.availableStock(d.data(),excluding:widget.editOrderId)};
          }
        });
      },onError:(_){if(mounted)setState(()=>_stockFromCache=true);});
    }

    _customersStream = FamilyApi.collection('customers').snapshots();
    _suppliersStream = FamilyApi.collection('suppliers').snapshots();
    _historySub =
        FamilyApi.collection('documents').snapshots(includeMetadataChanges:true).listen((snapshot) {
      if (!mounted || (snapshot.metadata.isFromCache && snapshot.docs.isEmpty)) return;
      setState(() {
        _history = SuggestionHistory.fromRows(snapshot.docs.map((doc)=>doc.data()), _historyMillis);
        if (!snapshot.metadata.isFromCache) _historyFromServer = true;
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    deliveryNote.dispose();
    paid.dispose();
    fee.dispose();
    discount.dispose();
    surcharge.dispose();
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
      setState(() {
        _cachedProducts = results[0].map(_MasterRecord.fromMap).toList();
        _cachedCustomers = results[1].map(_MasterRecord.fromMap).toList();
        _cachedSuppliers = results[2].map(_MasterRecord.fromMap).toList();
        _cachedStock = {
          for (final row in results[3])
            '${row['id']}': FamilyApi.availableStock(row,excluding:widget.editOrderId)
        };
        if (!_historyFromServer) _history = SuggestionHistory.fromRows(results[4], _historyMillis);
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
    if(editing&&l.productData==null)throw StateError('Mặt hàng không còn trong danh mục. Chọn lại mặt hàng.');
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
      if(kind=='sale') 'priceTier':l.wholesale?'wholesale':'retail',
      if(kind=='sale') 'note':l.note.text.trim(),
      if (kind == 'purchase')
        'salePriceVnd': parseOrderAmount(l.salePrice.text, 'Giá bán sau nhập'),
      if(kind=='purchase') 'saleWholesaleVnd':parseOrderAmount(l.saleWholesale.text,'Giá sỉ'),
      if(kind=='purchase' && l.threshold.text.isNotEmpty) 'retailThresholdMilli':parseOrderQuantity(l.threshold.text,'Ngưỡng'),
      if(kind=='purchase' && l.threshold.text.isNotEmpty) 'retailThresholdVnd':parseOrderAmount(l.thresholdPrice.text,'Giá theo ngưỡng'),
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
      return sum>available?'Tổng mặt hàng vượt tồn kê':null;
    } catch(_) {return 'Số lượng vượt giới hạn';}
  }
  String _saleStockLabel(LineDraft l) {
    final base='${l.productData?['baseUnit']??''}';
    try {
      final stock=_stockQuantities[l.product]??0;
      final available=stock<0?0:stock;
      final requested=_draftDemand()[l.product]??0;
      return 'Tồn kê: ${stockQuantity(available)} $base · Tổng trong đơn: ${stockQuantity(requested)} $base';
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
      final due = kind == 'purchase' ? orderGross([gross-discountAmount, feeAmount]) : orderGross([gross - discountAmount,parseOrderAmount(surcharge.text,'Phụ thu')]);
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
        'surchargeVnd': kind=='sale'?parseOrderAmount(surcharge.text,'Phụ thu'):0,
        'scheduledAt': scheduledAt.toIso8601String(),
        if (kind == 'sale' && deliveryNote.text.trim().isNotEmpty) 'deliveryNote': deliveryNote.text.trim(),
      };
      if(editing){
        final queued=await Store.instance.pendingOperations(uid:_formOwner,householdId:_formHousehold);
        if(queued.any((op)=>op.payload['orderId']==widget.editOrderId||op.payload['idempotencyKey']==widget.editOrderId)){
          throw StateError('Đơn có thao tác đang chờ đồng bộ. Kiểm tra hàng đợi trước khi sửa.');
        }
        if(_formOwner!=CloudSync.instance.currentUser?.uid||_formHousehold!=CloudSync.instance.householdId)throw StateError('Phiên đăng nhập đã thay đổi.');
        await FamilyApi.editSale(widget.editOrderId!,payload,expectedRevision:editRevision,editId:operationKey);
        if(mounted)Navigator.pop(context,true);
        return;
      }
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
      if(editing){
        if(mounted)await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Chưa xác nhận lưu sửa'),
          content:Text('$e\nHãy mở lại đơn để kiểm tra nội dung mới nhất nếu cần.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng'))],
        ));
        return;
      }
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
      var detail = 'v9.9.9 · $e';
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

  Future<void> _changeSaleGroup(List<_MasterRecord> docs,Map<String,dynamic>? customer) async {
    final id=partyId, fresh=newCustomer;
    if(id==null&&fresh==null)return;
    final before=customerGroup(customer??fresh);
    final next=await pickCustomerGroup(context,current:before,options:customerGroups(docs.map((d)=>d.data)),customerName:'${customer?['name']??fresh?['name']??'khách hàng'}',updatesCustomer:id!=null);
    if(next==null||!mounted||id!=partyId||fresh!=newCustomer||_formOwner!=CloudSync.instance.currentUser?.uid||_formHousehold!=CloudSync.instance.householdId)return;
    if(fresh!=null){setState(()=>newCustomer={...fresh,'group':next});return;}
    setState(()=>busy=true);
    try{await FamilyApi.changeCustomerGroup(id!,before,next);message('Đã lưu nhóm khách: $next');}
    catch(e){message('Chưa lưu được nhóm: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> _chooseSaleCustomer(List<_MasterRecord> docs) async {
    final choice = await showModalBottomSheet<_CustomerChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _OrderCustomerPicker(customers: docs, counts: _history.partyCounts('sale'), recent: _history.partyRecent('sale')),
    );
    if (!mounted || choice == null) return;
    if (choice.id != null) {
      setState(() {
        partyId = choice.id;
        newCustomer = null;
      });
      return;
    }
    final phoneQuery = CustomerSearch.isPhoneQuery(choice.query);
    final nameController = TextEditingController(text: phoneQuery ? '' : choice.query);
    final phoneController = TextEditingController(text: phoneQuery ? choice.query : '');
    final groupController = TextEditingController();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Thêm khách mới'),
        content: SingleChildScrollView(child:Column(mainAxisSize: MainAxisSize.min, children: [
          FieldCaption(label: 'Tên khách hàng *', child: TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration())),
          const SizedBox(height: 12),
          FieldCaption(label: 'Các số điện thoại (tùy chọn)', child: TextField(
              controller: phoneController,
              keyboardType: TextInputType.text, maxLength:240,
              decoration: const InputDecoration(
                  helperText:'Ngăn cách bằng dấu /'))),
          FieldCaption(label:'Nhóm khách hàng',child:TextField(controller:groupController,maxLength:60,decoration:const InputDecoration(hintText:'Khu A, Khu B, Khu xạ trị…'))),
          CustomerGroupOptions(existing:const [],builder:(ctx,groups,failed)=>Wrap(spacing:4,children:[for(final g in groups) ActionChip(label:Text(g),onPressed:()=>groupController.text=g),TextButton.icon(onPressed:()async{final n=await showAddCustomerGroup(ctx,groups);if(n!=null&&ctx.mounted)groupController.text=n;},icon:const Icon(Icons.add),label:const Text('Thêm nhóm mới'))])),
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
                    {'name': name, 'phone': contactPhones(phoneController.text).join(' / '),'group':groupController.text.trim()});
              },
              child: const Text('Dùng khách này')),
        ],
      ),
    );
    nameController.dispose();
    phoneController.dispose();groupController.dispose();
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

  bool get _samePurchaseSession => mounted && kind=='purchase' &&
      _formOwner!=null && _formHousehold!=null &&
      _formOwner==CloudSync.instance.currentUser?.uid &&
      _formHousehold==CloudSync.instance.householdId;

  Future<Map<String,String>?> _addPurchaseSupplier(BuildContext dialogContext,String query) async {
    if(!_samePurchaseSession)return null;
    final id=const Uuid().v4();
    return showQuickSupplier(dialogContext,query:query,save:(name,phone,address){
      if(!_samePurchaseSession)throw StateError('Đăng nhập lại và mở phiếu nhập mới.');
      return FamilyApi.createSupplierForPurchase(
        expectedHousehold:_formHousehold!,expectedActor:_formOwner!,
        id:id,name:name,phone:phone,address:address);
    });
  }

  void _selectPurchaseSupplier(Map<String,String>? result){
    if(result==null||!_samePurchaseSession)return;
    setState((){partyId=result['id'];_selectedSupplier=result;});
  }

  Future<void> _choosePurchaseSupplier(List<_MasterRecord> docs)async{
    final people=[for(final d in docs){'id':d.id,'name':'${d.data['name']??d.id}','phone':'${d.data['phone']??''}'}];
    final result=await chooseSupplier(context,people,counts:_history.partyCounts('purchase'),
      recent:_history.partyRecent('purchase'),onAdd:_addPurchaseSupplier);
    _selectPurchaseSupplier(result);
  }

  Future<QuickProductResult> _createPurchaseProduct(
      String id,String name,String category,String unit) async {
    final h=_formHousehold,actor=_formOwner;
    if(kind!='purchase'||h==null||actor==null||!mounted||
        actor!=CloudSync.instance.currentUser?.uid||h!=CloudSync.instance.householdId){
      throw StateError('Đăng nhập lại và mở phiếu nhập mới.');
    }
    return FamilyApi.createProductForPurchase(expectedHousehold:h,expectedActor:actor,
        id:id,name:name,category:category,unit:unit);
  }

  Future<void> _chooseProduct(List<_MasterRecord> docs, int index) async {
    final line = lines[index];
    final selected = await showModalBottomSheet<_MasterRecord>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductPicker(products: docs, kind: kind, counts: _history.productCounts(kind), recent: _history.productRecent(kind), preferred: _history.partnerProducts(kind, partyId), stock: _stockQuantities, stockFromCache: _stockFromCache, onCreate: kind=='purchase'?_createPurchaseProduct:null),
    );
    if (selected == null || !mounted || !lines.contains(line) ||
        _formOwner!=CloudSync.instance.currentUser?.uid || _formHousehold!=CloudSync.instance.householdId) return;
    final data = selected.data;
    setState(() {
      line.product = selected.id; line.manualPrice=false;
      line.productData = Map<String, dynamic>.from(data);
      line.productName = '${data['name'] ?? 'Mặt hàng đã chọn'}';
      line.unit.text = '${data['baseUnit'] ?? 'kg'}';
      line.factor.text = '1';
      final retail = (data['retailVnd'] as num?)?.round() ?? 0;
      if (kind == 'sale')
        line.price.text = moneyText(line.wholesale ? FamilyApi.wholesalePrice(data) : retail);
      else {
        final lastPurchase = (data['lastPurchaseVnd'] as num?)?.round() ?? 0;
        line.price.text = moneyText(lastPurchase);
        line.salePrice.text = moneyText(retail);
        line.saleWholesale.text=moneyText(FamilyApi.wholesalePrice(data));
        final threshold=(data['retailThresholdMilli'] as num?)?.toInt()??0;
        line.threshold.text=threshold>0?'${threshold/1000}':'';
        line.thresholdPrice.text=moneyText(data['retailThresholdVnd']??0);
        line.editSalePrice = retail <= 0;
      }
      _refreshTierPrices();
    });
  }

  void _refreshTierPrices() {
    if(kind!='sale')return;
    final totals=<String,int>{};
    for(final l in lines){if(l.product==null||l.wholesale||l.manualPrice||l.unit.text!=l.productData?['baseUnit'])continue;
      try{totals[l.product!]=(totals[l.product!]??0)+parseOrderQuantity(l.qty.text,'Số lượng');}catch(_){}
    }
    for(final l in lines){final p=l.productData;if(p==null||l.manualPrice||l.unit.text!=p['baseUnit'])continue;
      final threshold=(p['retailThresholdMilli'] as num?)?.toInt()??0;
      final tier=(p['retailThresholdVnd'] as num?)?.toInt()??0;
      l.price.text=moneyText(l.wholesale?FamilyApi.wholesalePrice(p):threshold>0&&tier>0&&(totals[l.product]??0)>=threshold?tier:p['retailVnd']??0);
    }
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
        FieldCaption(label: 'Đơn vị giao dịch', child: DropdownButtonFormField<String>(
          key: ValueKey(line.product), value: selected, isExpanded: true,
          decoration: const InputDecoration(),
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
                final amount = kind=='sale' && line.wholesale ? FamilyApi.wholesalePrice(product) : product[kind == 'purchase' ? 'lastPurchaseVnd' : 'retailVnd'];
                line.price.setAmount((amount as num?)?.round() ?? 0);
              }
            });
          },
        ))
      else
        Text('Đơn vị: $base', style: const TextStyle(fontWeight: FontWeight.w600)),
      if (factor == -1) ...[
        const SizedBox(height: 10),
        FieldCaption(label: '$base thực tế / 1 $selected', child: TextField(controller: line.factor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration( helperText: 'Nhập hệ số thực tế bắt buộc'))),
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
        : (goodsTotal - discountAmount).clamp(0, goodsTotal)+_amountValue(surcharge);
    final remaining = dueBeforePayment - paidAmount;
    final paymentInvalid =
        remaining < 0 || (discountAmount > goodsTotal);
    return Scaffold(
        appBar: AppBar(title: Text(editing?'Sửa đơn chưa giao':kind == 'purchase' ? 'Nhập hàng' : 'Bán hàng')),
        body: SafeArea(top: false, bottom: false, child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 752),
          child: AbsorbPointer(absorbing: busy, child: ListView(padding: const EdgeInsets.all(16), children: [
          if(editing)const Card(child:ListTile(leading:Icon(Icons.edit_note),title:Text('Đơn chưa giao'),subtitle:Text('Lưu thay đổi không xác nhận giao, không ghi kho hay công nợ. Cần kết nối mạng.'))),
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
                    if(newCustomer!=null||selected.isNotEmpty) Card(child:ListTile(
                      leading:const Icon(Icons.groups_outlined),
                      title:const Text('Nhóm khách / khu giao hàng'),
                      subtitle:Text(customerGroup(newCustomer??selected.first.data)),
                      trailing:const Icon(Icons.edit_outlined),
                      onTap:()=>_changeSaleGroup(docs,selected.isEmpty?null:selected.first.data),
                    )),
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
                    label:Text(selected.isEmpty?(_selectedSupplier?['name']??'Tìm nhà cung cấp'):'${selected.first.data['name']}',overflow:TextOverflow.ellipsis),
                    onPressed:()=>_choosePurchaseSupplier(docs),
                  )),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                          onPressed: () async => _selectPurchaseSupplier(await _addPurchaseSupplier(context,'')),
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
            : 'Tồn kho và công nợ chỉ cập nhật khi xác nhận đã giao; đơn chờ giữ hàng theo tồn kê.', style: const TextStyle(fontSize:12))),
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
                if (docs.isEmpty && kind != 'purchase') {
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
                                            : () => setState(() {
                                                lines.removeAt(i).dispose(); _refreshTierPrices();}))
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
                                    onPressed: kind=='sale' && selectableDocs.isEmpty
                                        ? null
                                        : () =>
                                            _chooseProduct(selectableDocs, i),
                                  ),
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
                                      FieldCaption(label: 'Số lượng', child: TextField(
                                        controller: lines[i].qty,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        onChanged: (_) => setState(_refreshTierPrices),
                                        decoration: InputDecoration(errorText:_saleStockError(lines[i])),
                                      )),
                                      FieldCaption(label: kind == 'purchase' ? 'Giá nhập (đ)' : 'Giá bán (đ)', child: TextField(
                                        controller: lines[i].price,
                                        keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
                                        onChanged: (_) => setState(() {lines[i].manualPrice=true;}),
                                        decoration: InputDecoration(),
                                      )),
                                    ];
                                    if (constraints.maxWidth < 275) {
                                      return Column(children: [fields[0], const SizedBox(height: 10), fields[1]]);
                                    }
                                    return Row(children: [Expanded(flex: 2, child: fields[0]), const SizedBox(width: 10), Expanded(flex: 3, child: fields[1])]);
                                  }),
                                  if (kind == 'sale' && lines[i].productData != null) Wrap(spacing:8,children:[
                                    for(final wholesale in [false,true]) ChoiceChip(label:Text(wholesale?'Giá sỉ':'Giá lẻ'),selected:lines[i].wholesale==wholesale,onSelected:(_)=>setState((){
                                      final l=lines[i]; l.wholesale=wholesale; l.manualPrice=false;
                                      final p=l.productData!;
                                      if(l.unit.text==p['baseUnit']) l.price.text=moneyText(wholesale?FamilyApi.wholesalePrice(p):p['retailVnd']??0);
                                      else l.price.clear();
                                      _refreshTierPrices();
                                    }))]),
                                  if (kind == 'sale') FieldCaption(label:'Ghi chú mặt hàng (tùy chọn)',child:TextField(controller:lines[i].note,maxLength:300,decoration:const InputDecoration(hintText:'Làm sạch, cắt khúc, đóng riêng…'))),
                                  if (kind == 'purchase') ...[
                                    const SizedBox(height: 10),
                                    if (!lines[i].editSalePrice)
                                      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                                        icon: const Icon(Icons.edit_outlined, size: 17),
                                        label: Text('Giá bán hiện tại: ${_formatVnd(_amountValue(lines[i].salePrice))}'),
                                        onPressed: () => setState(() => lines[i].editSalePrice = true),
                                      ))
                                    else FieldCaption(label: 'Giá bán lẻ sau nhập (đ / đơn vị chuẩn)', child: TextField(
                                      controller: lines[i].salePrice,
                                      onChanged: (_) => setState(() {}),
                                      keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
                                      decoration: const InputDecoration( helperText: '0: giữ giá hiện tại'),
                                    )),
                                    FieldCaption(label:'Giá bán sỉ (đ)',child:TextField(controller:lines[i].saleWholesale,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()])),
                                    const SizedBox(height:8),
                                    FieldCaption(label:'Ngưỡng giá lẻ (đơn vị chuẩn, bỏ trống nếu không dùng)',child:TextField(controller:lines[i].threshold,keyboardType:const TextInputType.numberWithOptions(decimal:true))),
                                    const SizedBox(height:8),
                                    FieldCaption(label:'Giá lẻ từ ngưỡng (đ)',child:TextField(controller:lines[i].thresholdPrice,keyboardType:TextInputType.number,inputFormatters:const [MoneyInput()])),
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
          if (widget.editOrderId!=null) Padding(padding:const EdgeInsets.only(bottom:6), child:Text('Chênh lệch thanh toán khi sửa phiếu được ghi vào quỹ ${CloudSync.instance.personName(CloudSync.instance.currentUser?.uid)}. Chỉ sửa khi đã thực thu, chi hoặc hoàn tiền tương ứng.')),
          Text('Quỹ ${CloudSync.instance.personName(CloudSync.instance.currentUser?.uid)} · ${kind=='sale'?'Người thu':'Người chi'}'),
          const SizedBox(height:6),
          FieldCaption(label: kind == 'sale' ? 'Khách đã trả (đ)' : 'Đã trả nhà cung cấp (đ)', child: TextField(
              controller: paid,
              keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  ))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: () => setState(() => paid.text = '0'), child: Text(kind == 'sale' ? 'Chưa thu tiền' : 'Chưa trả tiền')),
            FilledButton.tonal(style: FilledButton.styleFrom(backgroundColor: const Color(0xffd9f1e9), foregroundColor: const Color(0xff075b4e)), onPressed: () => setState(() => paid.text = moneyText(dueBeforePayment.toInt())), child: const Text('Thanh toán đủ')),
          ]),
          TextButton.icon(
            onPressed: () => setState(() => showAdjustments = !showAdjustments),
            icon: Icon(showAdjustments ? Icons.expand_less : Icons.expand_more),
            label: Text(kind == 'purchase' ? 'Giảm giá & phí nhà cung cấp' : 'Giảm giá & phụ thu (nếu có)'),
          ),
          if (kind == 'purchase' && (showAdjustments || fee.text != '0')) ...[
            const SizedBox(height: 8),
            FieldCaption(label: 'Phí trả nhà cung cấp (đ)', child: TextField(controller: fee, keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
              onChanged: (_) => setState(() {}), decoration: const InputDecoration(helperText:'Không gồm tiền trả bên vận chuyển'))),
          ],
          if(kind=='sale' && (showAdjustments||surcharge.text!='0')) FieldCaption(label: 'Phụ thu giao xa / thu thêm (đ)', child: TextField(controller:surcharge,keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],onChanged:(_)=>setState((){}),decoration:const InputDecoration(helperText:'Không hoàn lại khi trả hàng; ghi lý do ở ghi chú giao.'))),
          if (showAdjustments || discount.text != '0') ...[
            const SizedBox(height: 8),
            FieldCaption(label: 'Giảm giá (đ)', child: TextField(controller: discount, keyboardType: TextInputType.number, inputFormatters: const [MoneyInput()],
              onChanged: (_) => setState(() {}), decoration: const InputDecoration())),
          ],
          const SizedBox(height: 16),
          const Text('Chi phí ngoài đơn', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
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
              FieldCaption(label: 'Ghi chú giao hàng', child: TextField(controller: deliveryNote, maxLength: 500, maxLines: 2,
                decoration: const InputDecoration(hintText:'Địa điểm, giờ nhận, lưu ý'))),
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
                  if(kind=='sale' && _amountValue(surcharge)>0) _estimateRow('Phụ thu',_formatVnd(_amountValue(surcharge))),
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
              if(_draftError()!=null) Text(_draftError()!,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy || paymentInvalid || _draftError() != null ? null : save,
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                label: Text(busy ? 'Đang lưu…' : editing?'Lưu thay đổi':kind == 'purchase' ? 'Lưu phiếu nhập' : 'Lưu đơn hàng'),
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
  bool wholesale = false;
  bool manualPrice = false;
  final saleWholesale=MoneyController(text:"0"), threshold=TextEditingController(), thresholdPrice=MoneyController(text:"0");
  final note=TextEditingController();
  final unit = TextEditingController(text: 'kg'),
      qty = TextEditingController(text: '1'),
      factor = TextEditingController(text: '1'),
      price = MoneyController(text: '0'),
      salePrice = MoneyController(text: '0');
  void dispose() {
    note.dispose(); unit.dispose();
    qty.dispose();
    factor.dispose();
    price.dispose();
    salePrice.dispose(); saleWholesale.dispose(); threshold.dispose(); thresholdPrice.dispose();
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
  final Map<String, int> counts, recent;
  const _OrderCustomerPicker({required this.customers, required this.counts, required this.recent});
  @override
  State<_OrderCustomerPicker> createState() => _OrderCustomerPickerState();
}

class _OrderCustomerPickerState extends State<_OrderCustomerPicker> {
  String query = '', group='';
  final controller = TextEditingController();
  @override void dispose(){controller.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) {
    final matches = CustomerSearch.ordered(widget.customers.where((d)=>group.isEmpty||customerGroup(d.data)==group).toList(), query,
        name:(d)=>'${d.data['name']??''}',phone:(d)=>'${d.data['phone']??''}',
        count:(d)=>widget.counts[d.id]??0,recent:(d)=>widget.recent[d.id]??0);
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.fromLTRB(
          16, 4, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
          height: (MediaQuery.sizeOf(context).height-MediaQuery.viewInsetsOf(context).bottom).clamp(0.0,double.infinity).toDouble()*.72,
          child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children: [
            Text('Chọn khách hàng',textAlign:TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key:const Key('sale-add-customer-top'),
              onPressed:()=>Navigator.pop(context,_CustomerChoice.newCustomer(query.trim())),
              icon:const Icon(Icons.person_add_alt_1),
              label:const Text('Thêm khách mới'),
            ),
            const SizedBox(height:8),
            Expanded(child:CustomScrollView(
              keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
              slivers:[
                SliverToBoxAdapter(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  TextField(
                    controller:controller,onChanged:(v)=>setState(()=>query=v),
                    decoration:InputDecoration(
                      prefixIcon:const Icon(Icons.search),
                      suffixIcon:query.isEmpty?null:IconButton(tooltip:'Xóa tìm kiếm',icon:const Icon(Icons.clear),onPressed:(){controller.clear();setState(()=>query='');}),
                      hintText:'Tên, tên không dấu hoặc SĐT')),
                  const SizedBox(height:8),
                  CustomerGroupOptions(existing:[...customerGroups(widget.customers.map((d)=>d.data)),if(group.isNotEmpty)group],builder:(ctx,groups,failed)=>DropdownButtonFormField<String>(value:group,isExpanded:true,decoration:const InputDecoration(labelText:'Nhóm khách'),items:[const DropdownMenuItem(value:'',child:Text('Tất cả nhóm')),for(final g in groups)DropdownMenuItem(value:g,child:Text(g))],onChanged:(v)=>setState(()=>group=v??''))),
                  Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Text(query.trim().isEmpty?'Gợi ý: khách thường mua, gần đây':'Kết quả: ${matches.length}',style:Theme.of(context).textTheme.bodySmall)),
                ])),
                if(matches.isEmpty)const SliverToBoxAdapter(child:Padding(padding:EdgeInsets.all(12),child:Text('Không tìm thấy khách. Bấm Thêm khách mới ở trên để tạo.'))),
                SliverList(delegate:SliverChildBuilderDelegate((context,index){
                  final customer=matches[index];
                  return ListTile(
                    leading:const CircleAvatar(child:Icon(Icons.person_outline)),
                    title:Text('${customer.data['name']??''}'),
                    subtitle:Text([
                      '${customer.data['phone']??''}'.trim().isEmpty?'Chưa có số điện thoại':'${customer.data['phone']}',
                      customerGroup(customer.data),
                      if((widget.counts[customer.id]??0)>0) '${widget.counts[customer.id]} lần mua',
                    ].join(' · ')),
                    trailing:const Icon(Icons.chevron_right),
                    onTap:()=>Navigator.pop(context,_CustomerChoice.existing(customer.id)),
                  );
                },childCount:matches.length)),
              ],
            )),
          ])),
    ));
  }
}

class _ProductPicker extends StatefulWidget {
  final List<_MasterRecord> products;
  final String kind;
  final Map<String,int> counts, recent, preferred, stock;
  final bool stockFromCache;
  final Future<QuickProductResult> Function(String id,String name,String category,String unit)? onCreate;
  const _ProductPicker({required this.products, required this.kind, required this.counts, required this.recent, required this.preferred, required this.stock, required this.stockFromCache,this.onCreate});
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  String query = '';
  final controller = TextEditingController();
  bool creating=false;
  Future<void> _addProduct()async{
    final create=widget.onCreate;
    if(create==null||creating)return;
    // Keep the same request ID during dialog retries after an uncertain save.
    final id=const Uuid().v4();
    FocusScope.of(context).unfocus();
    setState(()=>creating=true);
    try{
      final result=await showDialog<QuickProductResult>(
        context:context,barrierDismissible:false,
        builder:(_)=>QuickProductDialog(initialName:query,save:(n,c,u)=>create(id,n,c,u)),
      );
      if(!mounted||result==null)return;
      Navigator.pop(context,_MasterRecord(result.id,result.data));
    }finally{if(mounted)setState(()=>creating=false);}
  }
  @override void dispose(){controller.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) {
    final matches = CustomerSearch.ordered(widget.products, query,
        name:(d)=>'${d.data['name']??''}',extra:(d)=>'${d.data['category']??''}',
        preferred:(d)=>widget.preferred[d.id]??0,
        count:(d)=>widget.counts[d.id]??0,recent:(d)=>widget.recent[d.id]??0);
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
                controller: controller,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty?null:IconButton(tooltip:'Xóa tìm kiếm',icon:const Icon(Icons.clear),onPressed:(){controller.clear();setState(()=>query='');}),
                    hintText: 'Tên hoặc nhóm hải sản')),
            const SizedBox(height: 8),
            Align(alignment:Alignment.centerLeft,child:Text(query.trim().isEmpty?'Gợi ý: mặt hàng thường giao dịch':'Kết quả: ${matches.length}',style:Theme.of(context).textTheme.bodySmall)),
            if(widget.kind=='purchase'&&widget.onCreate!=null)
              Padding(padding:const EdgeInsets.symmetric(vertical:6),child:SizedBox(width:double.infinity,child:
                FilledButton.tonalIcon(onPressed:creating?null:_addProduct,icon:const Icon(Icons.add),
                  label:const Text('Thêm hải sản mới')))),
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
                              FamilyApi.wholesalePrice(data);
                          return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                title: Text('${data['name'] ?? ''}'),
                                subtitle: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                                  Text(widget.kind == 'purchase'
                                    ? '$unit  ·  Giá nhập gần nhất: ${NumberFormat('#,##0', 'vi_VN').format(buy)} đ  ·  Giá bán lẻ: ${NumberFormat('#,##0', 'vi_VN').format(retail)} đ'
                                    : '$unit  ·  Bán lẻ: ${NumberFormat('#,##0', 'vi_VN').format(retail)} đ  ·  Bán sỉ: ${NumberFormat('#,##0', 'vi_VN').format(wholesale)} đ'),
                                  if (widget.kind == 'sale') Text('${widget.stockFromCache?'Tồn gần nhất':'Tồn kê'}: ${stockQuantity(widget.stock[doc.id]??0)} $unit', style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w600)),
                                  if ((widget.counts[doc.id]??0)>0) Text([
                                    if ((widget.preferred[doc.id]??0)>0) 'Đối tác quen',
                                    '${widget.counts[doc.id]} lần ${widget.kind=='sale'?'bán':'nhập'}',
                                  ].join(' · ')),
                                ]),
                                trailing: const Icon(Icons.chevron_right),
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
