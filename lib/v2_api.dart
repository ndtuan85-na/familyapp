import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'cloud_sync.dart';
import 'order_amount.dart';
import 'sale_stock.dart';
import 'server_transaction.dart';
import 'product_catalog_identity.dart';
import 'contact_vcard.dart';
import 'internal_use.dart';
import 'preorder_logic.dart';

class FamilyApi {
  static String get household =>
      CloudSync.instance.householdId ??
      (throw StateError('Đăng nhập tài khoản gia đình trước.'));
  static String get uid =>
      CloudSync.instance.currentUser?.uid ??
      (throw StateError('Phiên đăng nhập đã hết. Hãy đăng nhập lại.'));
  static FirebaseFirestore get db => FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> collection(String name) =>
      db.collection('households').doc(household).collection(name);
  static DocumentReference<Map<String, dynamic>> _doc(String name, String id) =>
      collection(name).doc(id);
  static int _int(dynamic v, String label, {int min = 0}) {
    if (v is! num || !v.isFinite || v != v.round() || v < min || v > 9007199254740991)
      throw StateError('$label không hợp lệ.');
    return v.toInt();
  }

  static String _text(dynamic v, String label, {int max = 150}) {
    if (v is! String || v.trim().isEmpty || v.length > max)
      throw StateError('$label không hợp lệ.');
    return v.trim();
  }

  static Map<String, dynamic> _normalizeLines(dynamic source) {
    if (source is! List || source.isEmpty || source.length > 100)
      throw StateError('Phiếu cần từ 1 đến 100 mặt hàng.');
    final rows = <Map<String, dynamic>>[];
    for (final raw in source) {
      final line = Map<String, dynamic>.from(raw as Map);
      final productId = _text(line['productId'], 'Mã hàng', max: 100);
      final q = _int(line['quantityMilli'], 'Số lượng', min: 1);
      final factor = _int(line['factorMilli'], 'Hệ số quy đổi', min: 1);
      final base = orderBaseMilli(q, factor);
      final unit = _text(line['unit'], 'Đơn vị', max: 30);
      final price = _int(line['unitPrice'], 'Đơn giá');
      final normalized = <String, dynamic>{
        'productId': productId,
        'quantityMilli': q,
        'factorMilli': factor,
        'baseMilli': base,
        'unit': unit,
        'unitPrice': price,
        'total': orderLineTotal(q, price),
        if(line['priceTier']!=null) 'priceTier':line['priceTier']=='wholesale'?'wholesale':'retail'
      };
      final lineNote='${line['note']??''}'.trim();
      if(lineNote.length>300)throw StateError('Ghi chú mặt hàng tối đa 300 ký tự.');
      if(lineNote.isNotEmpty)normalized['note']=lineNote;
      if (line['salePriceVnd'] != null) {
        normalized['salePriceVnd'] =
            _int(line['salePriceVnd'], 'Giá bán sau nhập');
      }
      for(final key in ['saleWholesaleVnd','retailThresholdMilli','retailThresholdVnd']) {
        if(line[key]!=null) normalized[key]=_int(line[key],key);
      }
      rows.add(normalized);
    }
    return {'lines': rows};
  }

  static Future<Map<String, dynamic>> _productData(String id) async =>
      (await _doc('products', id).get()).data() ??
      (throw StateError('Mặt hàng không tồn tại: $id'));
  static void _validateProductLine(
      Map<String, dynamic> line, Map<String, dynamic> p) {
    final unit = line['unit'];
    final factor = line['factorMilli'];
    final units = Map<String, dynamic>.from((p['units'] as Map?) ?? const {});
    if (unit != p['baseUnit'] && units[unit] != factor && units[unit] != -1)
      throw StateError('Chưa cấu hình đơn vị quy đổi: $unit');
    if (unit == p['baseUnit'] && factor != 1000)
      throw StateError('Hệ số của đơn vị chuẩn phải là 1.');
  }

  // Reservation map is stored on the same stock document as physical stock.
  static int wholesalePrice(Map<String,dynamic> p) {
    final retail=(p['retailVnd'] as num?)?.round()??0;
    final wholesale=(p['wholesaleVnd'] as num?)?.round()??0;
    return p['wholesaleConfigured']==true || wholesale>0 ? wholesale : retail;
  }
  static Map<String,dynamic> _holds(Map<String,dynamic> stock) => Map<String,dynamic>.from(stock['holds'] as Map? ?? {});
  static int availableStock(Map<String,dynamic> stock, {String? excluding}) =>
      _int(stock['qtyMilli']??0,'Tồn kho') - _holds(stock).entries.where((e)=>e.key!=excluding).fold<int>(0,(n,e)=>n+_int(e.value,'Giữ hàng'));
  static Future<void> _reserve(FamilyTransaction tx, DocumentReference<Map<String,dynamic>> Function(String) ref, String id, Map<String,int> demand, Iterable<String> oldIds) async {
    final updates=<String,Map<String,dynamic>>{};
    for(final pid in {...demand.keys,...oldIds}) {
      final data=(await tx.get(ref(pid))).data()??{};
      final requested=demand[pid]??0;
      final available=availableStock(data,excluding:id);
      if(requested>0 && requested>available) throw SaleStockLimit(pid,requested,available<0?0:available,'');
      final holds=_holds(data);
      if(requested==0) {holds.remove(id);} else {holds[id]=requested;}
      updates[pid]=holds;
    }
    for(final e in updates.entries) {tx.set(ref(e.key),{'holds':e.value},SetOptions(mergeFields:['holds']));}
  }

  static Future<Map<String, dynamic>> post(
          Map<String, dynamic> payload) async =>
      _postLedger(payload);
  static Future<Map<String, dynamic>> createOrder(
      Map<String, dynamic> payload) async {
    final actor = uid;
    final hid = household;
    DocumentReference<Map<String, dynamic>> scopedDoc(String collectionName, String docId) =>
        db.collection('households').doc(hid).collection(collectionName).doc(docId);
    void checkSession() {
      if (CloudSync.instance.currentUser?.uid != actor || CloudSync.instance.householdId != hid) {
        throw StateError('Phiên đăng nhập đã thay đổi; giữ phiếu để đồng bộ lại.');
      }
    }

    final id = _text(payload['idempotencyKey'], 'Mã phiếu', max: 100),
        kind = _text(payload['kind'], 'Loại phiếu', max: 20);
    if (!RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(id) ||
        !['purchase', 'sale'].contains(kind))
      throw StateError('Mã hoặc loại phiếu không hợp lệ.');
    // A retry after a committed write must not depend on current master data.
    final saved = await scopedDoc('orders', id)
        .get(const GetOptions(source: Source.server));
    if (saved.exists) {
      if (saved.data()?['createdBy'] != actor || saved.data()?['kind'] != kind) {
        throw StateError('Mã phiếu đã được sử dụng.');
      }
      return {'id': id, 'status': saved.data()?['status']};
    }
    final immediatePurchase = kind == 'purchase' && payload['receiptMode'] == 'immediate';
    final partyKind = kind == 'purchase' ? 'suppliers' : 'customers';
    final newParty = payload['newCounterparty'] is Map
        ? Map<String, dynamic>.from(payload['newCounterparty'] as Map)
        : null;
    final requestedPartyId = '${payload['counterpartyId'] ?? ''}'.trim();
    late final String partyId;
    late final String partyName;
    if (requestedPartyId.isNotEmpty) {
      partyId = _text(requestedPartyId, 'Khách hàng/nhà cung cấp', max: 100);
      final party = await scopedDoc(partyKind, partyId).get();
      if (!party.exists) {
        throw StateError(
            'Không tìm thấy ${kind == 'purchase' ? 'nhà cung cấp' : 'khách hàng'}.');
      }
      partyName = '${party.data()?['name'] ?? ''}';
    } else if (kind == 'sale' && newParty != null) {
      partyId =
          _text(payload['newCounterpartyId'], 'Mã khách hàng mới', max: 100);
      partyName = _text(newParty['name'], 'Tên khách hàng', max: 120);
      newParty['name'] = partyName;
      newParty['phone'] = '${newParty['phone'] ?? ''}'.trim();
    } else {
      throw StateError(kind == 'purchase'
          ? 'Hãy chọn nhà cung cấp.'
          : 'Hãy chọn khách đã mua hoặc thêm khách mới.');
    }
    final partyRef = scopedDoc(partyKind, partyId);
    final lines = _normalizeLines(payload['lines'])['lines']
        as List<Map<String, dynamic>>;
    final at = DateTime.tryParse('${payload['scheduledAt']}');
    if (at == null) throw StateError('Ngày giờ dự kiến không hợp lệ.');
    final paid = _int(payload['paidVnd'] ?? 0, 'Tiền đã trả/thu'),
        fee = _int(payload['feeVnd'] ?? 0, 'Chi phí nhập'),
        discount = _int(payload['discountVnd'] ?? 0, 'Chiết khấu');
    final gross = orderGross(lines.map((l) => l['total'] as int));
    final surcharge = kind == 'sale' ? _int(payload['surchargeVnd'] ?? 0, 'Phụ thu') : 0;
    if (kind == 'purchase' && discount > gross) throw StateError('Giảm giá vượt tiền hàng nhập.');
    if (kind == 'purchase' && gross <= 0) throw StateError('Tổng tiền hàng nhập phải lớn hơn 0.');
    if (kind == 'purchase' && paid > orderGross([gross - discount, fee]))
      throw StateError('Tiền trả vượt tổng tiền nhập.');
    if (kind == 'sale' && (discount > gross || paid > orderGross([gross - discount, surcharge])))
      throw StateError('Tiền thu/chiết khấu vượt tổng tiền bán.');
    final deliveryNote = kind == 'sale' ? '${payload['deliveryNote'] ?? ''}'.trim() : '';
    if (deliveryNote.length > 500) throw StateError('Ghi chú giao hàng tối đa 500 ký tự.');
    final ref = scopedDoc('orders', id);
    return FamilyServer.runTransaction((tx) async {
      checkSession();
      final existing = await tx.get(ref);
      if (existing.exists) {
        if (existing.data()?['createdBy'] != actor || existing.data()?['kind'] != kind)
          throw StateError('Mã phiếu đã được sử dụng.');
        return {'id': id, 'status': existing.data()?['status']};
      }
      final partySnap = await tx.get(partyRef);
      final products = <String, Map<String, dynamic>>{};
      for (final line in lines) {
        final productId = line['productId'] as String;
        if (!products.containsKey(productId)) {
          final snap = await tx.get(scopedDoc('products', productId));
          products[productId] = snap.data() ??
              (throw StateError('Mặt hàng không tồn tại: $productId'));
        }
        _validateProductLine(line, products[productId]!);
      }
      if (kind == 'sale') {
        await _reserve(tx,(pid)=>scopedDoc('stock',pid),id,saleDemandByProduct(lines),[]);
      }
      checkSession();
      if (!partySnap.exists) {
        if (newParty == null || kind != 'sale') {
          throw StateError(
              'Khách hàng/nhà cung cấp vừa chọn không còn tồn tại.');
        }
        tx.set(partyRef, {
          'name': partyName,
          'phone': newParty['phone'],
          'address': '${newParty['address'] ?? ''}',
          'group': customerGroup(newParty),
          'createdAt': serverStamp,
          'createdBy': actor,
        });
      }
      final savedPartyName = '${partySnap.data()?['name'] ?? partyName}';
      final names = {for (final e in products.entries) e.key: e.value['name']};
      final cooked = lines.map((l) => {...l, 'productName': names[l['productId']]}).toList();
      final order = <String,dynamic>{
        'kind': kind, 'counterpartyId': partyId, 'counterpartyName': savedPartyName,
        if (kind == 'sale') ...{
          'counterpartyGroup':customerGroup(partySnap.data()??newParty),
          'counterpartyPhone': '${partySnap.data()?['phone'] ?? newParty?['phone'] ?? ''}'.trim(),
          'counterpartyAddress': '${partySnap.data()?['address'] ?? newParty?['address'] ?? ''}'.trim(),
          if (deliveryNote.isNotEmpty) 'deliveryNote': deliveryNote,
        },
        'lines': cooked, 'surchargeVnd': surcharge, 'paidVnd': paid, 'feeVnd': fee, 'discountVnd': discount,
        'grossVnd': gross, 'scheduledAt': Timestamp.fromDate(at.toUtc()),
        'status': 'pending', if(kind=='sale') 'reservationVersion':1, 'reminderSent': false, 'overdueSent': false,
        'createdBy': actor, 'createdAt': serverStamp
      };
      if (immediatePurchase) {
        // All reads before writes. New receipts post atomically: no intermediate pending purchase.
        final postedRef = scopedDoc('documents', '${id}_posted');
        final posted = await tx.get(postedRef);
        if (posted.exists) throw StateError('Mã chứng từ đã được sử dụng.');
        final balRef = scopedDoc('balances', 'supplier_$partyId');
        final bal = await tx.get(balRef);
        final stock = <String, Map<String,dynamic>>{};
        for (final pid in products.keys) {
          final snap = await tx.get(scopedDoc('stock', pid));
          stock[pid] = snap.data() ?? {};
        }
        final rows = _purchaseCostRows(cooked, fee, gross, discount);
        final contributions = _purchaseContributions(rows);
        final due = gross - discount + fee - paid;
        final nextBalance = orderGross([_int(bal.data()?['balanceVnd'] ?? 0, 'Công nợ NCC'), due]);
        final versions = <String,int>{};
        checkSession();
        for (final pid in products.keys) {
          final old = stock[pid]!, delta = contributions[pid]!;
          final nextVersion = orderGross([_int(old['version'] ?? 0, 'Phiên bản tồn'), delta['count']!]);
          versions[pid] = nextVersion;
          tx.set(scopedDoc('stock', pid), {
            'holds':_holds(old),
            'qtyMilli': orderGross([_int(old['qtyMilli'] ?? 0, 'Tồn kho'), delta['qty']!]),
            'valueVnd': orderGross([_int(old['valueVnd'] ?? 0, 'Giá trị tồn'), delta['value']!]),
            'version': nextVersion,
            'updatedAt': serverStamp,
          });
        }
        for (final e in _purchasePriceUpdates(cooked).entries) {
          tx.set(scopedDoc('products', e.key), e.value, SetOptions(merge:true));
        }
        tx.set(balRef, {'balanceVnd':nextBalance,'updatedAt':serverStamp}, SetOptions(merge:true));
        tx.set(postedRef, {
          'kind':'purchase','counterpartyId':partyId,'counterpartyName':savedPartyName,
          'relatedId':id,'lines':rows,'feeVnd':fee,'discountVnd':discount,'paidVnd':paid,'dueVnd':due,
          'returnedMilli':<String,int>{},'status':'posted','stockVersions':versions,
          'createdBy':actor,'createdAt':serverStamp,'revision':0,
          'summary':_purchaseSummary(gross,paid,due),
        });
        tx.set(ref, {...order,'status':'confirmed','confirmedBy':actor,
          'confirmedAt':serverStamp,'documentId':postedRef.id,'revision':0});
        tx.set(scopedDoc('notifications', '${id}_created'),
          _notice('Đã nhập hàng', '$savedPartyName: $gross đ', 'orderConfirmed', id));
        return {'id':id,'status':'confirmed','documentId':postedRef.id};
      }
      tx.set(ref, order);
      tx.set(scopedDoc('notifications', '${id}_created'),
        _notice(kind=='purchase'?'Phiếu nhập cũ chưa ghi':'Đơn chưa giao mới', '$savedPartyName: $gross đ · dự kiến ${at.toLocal()}', 'orderCreated', id));
      return {'id':id,'status':'pending'};
    });
  }

  static List<Map<String,dynamic>> _purchaseCostRows(List<Map<String,dynamic>> lines,int fee,int gross,[int discount=0]) {
    final discounts=purchaseDiscountParts(lines.map((l)=>l['total'] as int).toList(),discount);
    if (gross <= 0) throw StateError('Tổng tiền hàng nhập phải lớn hơn 0.');
    var allocated = 0;
    return List.generate(lines.length, (i) {
      final line = lines[i];
      final part = i == lines.length - 1 ? fee - allocated
          : (BigInt.from(fee) * BigInt.from(line['total'] as int) ~/ BigInt.from(gross)).toInt();
      allocated += part;
      return {...line, 'allocatedFeeVnd':part,'allocatedDiscountVnd':discounts[i]};
    });
  }

  static Map<String,Map<String,int>> _purchaseContributions(List<Map<String,dynamic>> rows) {
    final result = <String,Map<String,int>>{};
    for (final l in rows) {
      final p = result.putIfAbsent(l['productId'] as String, () => {'qty':0,'value':0,'count':0});
      p['qty'] = orderGross([p['qty']!,_int(l['baseMilli'],'Số lượng chuẩn',min:1)]);
      p['value'] = orderGross([p['value']!,_int(l['total'],'Tiền hàng')-_int(l['allocatedDiscountVnd']??0,'Giảm giá'),_int(l['allocatedFeeVnd'] ?? 0,'Phí')]);
      p['count'] = p['count']! + 1;
    }
    return result;
  }

  static Map<String,Map<String,dynamic>> _purchasePriceUpdates(List<Map<String,dynamic>> rows) {
    final updates = <String,Map<String,dynamic>>{};
    for (final l in rows) {
      final p = updates.putIfAbsent(l['productId'] as String, () => {});
      p['lastPurchaseVnd'] = ((l['unitPrice'] as int) * 1000 / (l['factorMilli'] as int)).round();
      final salePrice = l['salePriceVnd'];
      if (salePrice is int && salePrice > 0) p['retailVnd'] = salePrice;
      if(l['saleWholesaleVnd'] is int && l['saleWholesaleVnd']>0) {p['wholesaleVnd']=l['saleWholesaleVnd'];p['wholesaleConfigured']=true;}
      if(l['retailThresholdMilli'] is int && l['retailThresholdVnd'] is int) {p['retailThresholdMilli']=l['retailThresholdMilli'];p['retailThresholdVnd']=l['retailThresholdVnd'];}
    }
    return updates;
  }
  static Map<String,dynamic> _purchaseSummary(int gross,int paid,int due) =>
    {'grossVnd':gross,'cogsVnd':0,'paidVnd':paid,'receivableDelta':0,'payableDelta':due};

  // With average-cost inventory we cannot identify a physical lot. Exact stock
  // versions conservatively protect all subsequent stock movements (including receipts).
  static void _checkPurchaseEdit(Map<String,dynamic> order,Map<String,dynamic> doc,
      Map<String,Map<String,dynamic>> stocks) {
    if (order['kind']!='purchase' || order['status']!='confirmed' ||
        doc['kind']!='purchase' || doc['status']!='posted' ||
        doc['counterpartyId'] != order['counterpartyId']) {
      throw StateError('Phiếu nhập không còn hợp lệ.');
    }
    final returned = Map<String,dynamic>.from(doc['returnedMilli'] as Map? ?? const {});
    if (returned.values.any((x)=>x is num && x>0)) throw StateError('Phiếu đã phát sinh trả hàng, không được sửa.');
    final originalDue = _int(order['grossVnd'],'Tiền hàng') + _int(order['feeVnd']??0,'Chi phí') - _int(order['discountVnd']??0,'Giảm giá') - _int(order['paidVnd']??0,'Tiền trả');
    if (doc['dueVnd'] != originalDue) throw StateError('Phiếu đã phát sinh thanh toán công nợ, không được sửa.');
    final versions = Map<String,dynamic>.from(doc['stockVersions'] as Map? ?? const {});
    for (final e in stocks.entries) {
      if (versions[e.key] == null || e.value['version'] != versions[e.key]) {
        throw StateError('Mặt hàng đã phát sinh giao dịch tồn kho sau phiếu này. Không sửa phiếu gốc; nếu còn hàng, lập phiếu trả NCC.');
      }
    }
  }

  static Future<Map<String,dynamic>> purchaseForEdit(String orderId) async {
    final actor=uid, hid=household;
    DocumentReference<Map<String,dynamic>> ref(String c,String id) => db.collection('households').doc(hid).collection(c).doc(id);
    final o = (await ref('orders',orderId).get(const GetOptions(source:Source.server))).data();
    if (o==null || o['documentId'] is! String) throw StateError('Không tìm thấy chứng từ nhập.');
    final d = (await ref('documents',o['documentId'] as String).get(const GetOptions(source:Source.server))).data();
    if (d==null || d['relatedId']!=orderId) throw StateError('Không tìm thấy chứng từ nhập liên kết.');
    final stocks = <String,Map<String,dynamic>>{};
    for (final l in (d['lines'] as List).cast<Map>()) {
      final pid = l['productId'] as String;
      stocks[pid] = (await ref('stock',pid).get(const GetOptions(source:Source.server))).data() ?? {};
    }
    if(CloudSync.instance.currentUser?.uid!=actor || CloudSync.instance.householdId!=hid) throw StateError('Phiên đăng nhập đã thay đổi.');
    _checkPurchaseEdit(o,d,stocks);
    return o;
  }

  static Future<void> editPurchase(String orderId, Map<String,dynamic> payload) async {
    final actor = uid, hid = household;
    DocumentReference<Map<String,dynamic>> ref(String c,String id) =>
        db.collection('households').doc(hid).collection(c).doc(id);
    final expected = _int(payload['revision'],'Phiên bản sửa');
    final editId = _text(payload['editId'],'Mã sửa',max:40);
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(editId)) throw StateError('Mã sửa không hợp lệ.');
    final lines = _normalizeLines(payload['lines'])['lines'] as List<Map<String,dynamic>>;
    final paid = _int(payload['paidVnd'],'Tiền trả'), fee = _int(payload['feeVnd'],'Chi phí');
    final gross = orderGross(lines.map((l)=>l['total'] as int));
    final discount = _int(payload['discountVnd']??0,'Giảm giá');
    if(discount>gross)throw StateError('Giảm giá vượt tiền hàng.');
    final due = orderGross([gross-discount,fee])-paid;
    if (gross<=0 || due<0) throw StateError('Tiền hàng hoặc tiền đã trả không hợp lệ.');
    final at = DateTime.tryParse('${payload['scheduledAt']}');
    if (at==null || at.isAfter(DateTime.now())) throw StateError('Ngày nhập không hợp lệ hoặc ở tương lai.');
    final party = _text(payload['counterpartyId'],'Nhà cung cấp',max:100);
    final requestKey=jsonEncode({'revision':expected,'party':party,'date':at.toUtc().toIso8601String(),'lines':lines,'paid':paid,'fee':fee,if(discount!=0)'discount':discount});
    final oref = ref('orders',orderId), audit = ref('documents','${orderId}_edit_$editId');
    await FamilyServer.runTransaction<void>((tx) async {
      if (CloudSync.instance.currentUser?.uid!=actor || CloudSync.instance.householdId!=hid) throw StateError('Phiên đăng nhập đã thay đổi.');
      final prior = await tx.get(audit);
      if (prior.exists) {
        if(prior.data()?['requestKey']==requestKey && prior.data()?['createdBy']==actor) return;
        throw StateError('Lần sửa trước đã lưu. Mở lại phiếu để sửa tiếp.');
      }
      final o = (await tx.get(oref)).data();
      if (o==null || o['documentId'] is! String || (o['revision']??0)!=expected) throw StateError('Phiếu đã thay đổi. Mở lại để sửa.');
      final dref = ref('documents',o['documentId'] as String);
      final d = (await tx.get(dref)).data();
      if (d==null || d['relatedId']!=orderId || (d['revision']??0)!=expected) throw StateError('Chứng từ gốc đã thay đổi hoặc không khớp.');
      if(!payload.containsKey('discountVnd')&&_int(o['discountVnd']??0,'Giảm giá')>0)throw StateError('Hãy cập nhật ứng dụng trước khi sửa phiếu có giảm giá.');
      final oldLines = (d['lines'] as List).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
      if (lines.length!=oldLines.length) throw StateError('Không thêm hoặc xóa dòng hàng khi sửa phiếu đã ghi sổ.');
      final stocks = <String,Map<String,dynamic>>{}, products = <String,Map<String,dynamic>>{};
      final cooked = <Map<String,dynamic>>[];
      for(var i=0;i<lines.length;i++) {
        final l=lines[i], old=oldLines[i];
        if (l['productId']!=old['productId'] || l['unit']!=old['unit'] || l['factorMilli']!=old['factorMilli']) {
          throw StateError('Không đổi mặt hàng, đơn vị hay hệ số của dòng đã ghi sổ.');
        }
        final pid=l['productId'] as String;
        if(!stocks.containsKey(pid)) {
          stocks[pid]=(await tx.get(ref('stock',pid))).data()??{};
          products[pid]=(await tx.get(ref('products',pid))).data()??(throw StateError('Mặt hàng không tồn tại.'));
        }
        _validateProductLine(l,products[pid]!);
        cooked.add({...l,'productName':old['productName']??products[pid]!['name']});
      }
      _checkPurchaseEdit(o,d,stocks);
      final supplier = (await tx.get(ref('suppliers',party))).data();
      if(supplier==null) throw StateError('Không tìm thấy nhà cung cấp.');
      final oldParty=o['counterpartyId'] as String;
      final oldBalRef=ref('balances','supplier_$oldParty'), newBalRef=ref('balances','supplier_$party');
      final oldBal=_int((await tx.get(oldBalRef)).data()?['balanceVnd']??0,'Công nợ NCC');
      final newBal=party==oldParty?oldBal:_int((await tx.get(newBalRef)).data()?['balanceVnd']??0,'Công nợ NCC');
      final oldDue=_int(d['dueVnd'],'Công nợ phiếu');
      if(oldBal<oldDue) throw StateError('Công nợ không khớp, không thể sửa.');
      final oldTotals=_purchaseContributions(oldLines), newRows=_purchaseCostRows(cooked,fee,gross,discount),
        newTotals=_purchaseContributions(newRows);
      final versions=<String,int>{};
      final nextStock=<String,Map<String,dynamic>>{};
      for(final pid in stocks.keys) {
        final x=stocks[pid]!, old=oldTotals[pid]!, next=newTotals[pid]!;
        final currentQty=_int(x['qtyMilli'],'Tồn kho'), currentValue=_int(x['valueVnd'],'Giá trị tồn');
        if(currentQty<old['qty']! || currentValue<old['value']!) throw StateError('Tồn kho không đủ để đảo phần nhập cũ.');
        final quantity=orderGross([currentQty-old['qty']!,next['qty']!]);
        final value=orderGross([currentValue-old['value']!,next['value']!]);
        _int(quantity,'Tồn kho sau sửa'); _int(value,'Giá trị tồn sau sửa');
        versions[pid]=orderGross([_int(x['version'],'Phiên bản tồn'),1]);
        if(quantity < currentQty-availableStock(x)) throw StateError('Không đủ tồn kê sau sửa phiếu nhập.');
        nextStock[pid]={'holds':_holds(x),'qtyMilli':quantity,'valueVnd':value,'version':versions[pid],
          'updatedAt':serverStamp};
      }
      if (CloudSync.instance.currentUser?.uid!=actor || CloudSync.instance.householdId!=hid) throw StateError('Phiên đăng nhập đã thay đổi.');
      for(final e in nextStock.entries) { tx.set(ref('stock',e.key),e.value); }
      // Update last import cost, never override a subsequently maintained retail price.
      for(final e in _purchasePriceUpdates(cooked).entries) {
        tx.set(ref('products',e.key),{'lastPurchaseVnd':e.value['lastPurchaseVnd']},SetOptions(merge:true));
      }
      if(party!=oldParty) tx.set(oldBalRef,{'balanceVnd':oldBal-oldDue,'updatedAt':serverStamp},SetOptions(merge:true));
      tx.set(newBalRef,{'balanceVnd':orderGross([party==oldParty?oldBal-oldDue:newBal,due]),'updatedAt':serverStamp},SetOptions(merge:true));
      final revision=expected+1, name='${supplier['name']??''}';
      final meta={'revision':revision,'editedBy':actor,'editedAt':serverStamp};
      tx.update(oref,{...meta,'counterpartyId':party,'counterpartyName':name,'lines':cooked,
        'grossVnd':gross,'feeVnd':fee,'discountVnd':discount,'paidVnd':paid,'scheduledAt':Timestamp.fromDate(at.toUtc())});
      tx.update(dref,{...meta,'counterpartyId':party,'counterpartyName':name,'lines':newRows,
        'feeVnd':fee,'discountVnd':discount,'paidVnd':paid,'dueVnd':due,'stockVersions':versions,'summary':_purchaseSummary(gross,paid,due)});
      tx.set(_doc('notifications', audit.id), _notice('Đã sửa phiếu nhập', name, 'purchaseEdited', orderId));
      tx.set(audit,{'kind':'purchaseEditAudit','status':'audit','relatedId':orderId,'originalId':dref.id,
        'beforeOrder':o,'beforeDocument':d,'requestKey':requestKey,'revision':revision,'createdBy':actor,'createdAt':serverStamp});
    });
  }

  static Future<Map<String, dynamic>> createExpense(
      Map<String, dynamic> payload) async {
    final id = _text(payload['idempotencyKey'], 'Mã chi phí', max: 100);
    if (!RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(id)) {
      throw StateError('Mã chi phí không hợp lệ.');
    }
    final category = _text(payload['category'], 'Loại chi phí', max: 80);
    final amount = _int(payload['amountVnd'], 'Số tiền', min: 1);
    final periodType = _text(payload['periodType'], 'Kỳ áp dụng', max: 10);
    final periodKey =
        _text(payload['periodKey'], 'Ngày/tháng áp dụng', max: 10);
    final validKey = periodType == 'day'
        ? RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(periodKey)
        : periodType == 'month' && RegExp(r'^\d{4}-\d{2}$').hasMatch(periodKey);
    if (!validKey) throw StateError('Ngày hoặc tháng áp dụng không hợp lệ.');
    final ref = _doc('documents', id);
    final notice = _doc('notifications', '${id}_created');
    return FamilyServer.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (existing.exists) return {'id': id, 'alreadySaved': true};
      tx.set(ref, {
        'kind': 'expense',
        'category': category,
        'amountVnd': amount,
        'periodType': periodType,
        'periodKey': periodKey,
        'note': '${payload['note'] ?? ''}'.trim(),
        'status': 'posted',
        'createdAt': serverStamp,
        'createdBy': uid,
      });
      tx.set(
          notice,
          _notice(
            'Đã ghi nhận chi phí',
            '$category · $amount đ · ${periodType == 'month' ? 'tháng' : 'ngày'} $periodKey',
            'expenseRecorded',
            id,
          ));
      return {'id': id, 'alreadySaved': false};
    });
  }

  /// Read fresh server data before opening the editor; local cache is not authoritative.
  static Future<Map<String,dynamic>> saleForEdit(String orderId) async {
    final actor=uid, hid=household;
    final root=db.collection('households').doc(hid);
    final order=(await root.collection('orders').doc(orderId).get(const GetOptions(source:Source.server))).data();
    if(order==null||order['kind']!='sale'||order['status']!='pending')throw StateError('Chỉ sửa đơn bán chưa giao.');
    final posted=await root.collection('documents').doc('${orderId}_posted').get(const GetOptions(source:Source.server));
    if(posted.exists)throw StateError('Đơn đã ghi sổ, không thể sửa.');
    final products=<String,Map<String,dynamic>>{};
    for(final line in (order['lines'] as List).cast<Map>()){
      final id=line['productId'] as String;
      if(!products.containsKey(id)){
        final snap=await root.collection('products').doc(id).get(const GetOptions(source:Source.server));
        if(snap.exists)products[id]=snap.data()!;
      }
    }
    if(CloudSync.instance.currentUser?.uid!=actor||CloudSync.instance.householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
    return {'order':order,'products':products};
  }

  /// A pending sale has not posted stock or debt. Edit only its order document
  /// (plus audit and optional new customer) in an online, revision-checked transaction.
  static Future<void> editSale(String orderId, Map<String,dynamic> payload, {required int expectedRevision, required String editId}) async {
    final actor=uid,hid=household;
    void checkSession(){if(CloudSync.instance.currentUser?.uid!=actor||CloudSync.instance.householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');}
    if(!RegExp(r'^[A-Za-z0-9_-]{8,40}$').hasMatch(editId))throw StateError('Mã sửa không hợp lệ.');
    final root=db.collection('households').doc(hid);
    final ref=root.collection('orders').doc(orderId);
    final audit=root.collection('documents').doc('${orderId}_saleedit_$editId');
    final posted=root.collection('documents').doc('${orderId}_posted');
    final lines=_normalizeLines(payload['lines'])['lines'] as List<Map<String,dynamic>>;
    final gross=orderGross(lines.map((l)=>l['total'] as int));
    final surcharge=_int(payload['surchargeVnd']??0,'Phụ thu');
    final discount=_int(payload['discountVnd']??0,'Giảm giá'),paid=_int(payload['paidVnd']??0,'Tiền đã thu');
    if(discount>gross||paid>orderGross([gross-discount,surcharge]))throw StateError('Tiền thu hoặc giảm giá vượt tổng tiền.');
    final at=DateTime.tryParse('${payload['scheduledAt']}');
    if(at==null)throw StateError('Ngày hẹn giao không hợp lệ.');
    final note='${payload['deliveryNote']??''}'.trim();
    if(note.length>500)throw StateError('Ghi chú tối đa 500 ký tự.');
    final newParty=payload['newCounterparty'] is Map?Map<String,dynamic>.from(payload['newCounterparty'] as Map):null;
    final existingId='${payload['counterpartyId']??''}'.trim();
    final partyId=existingId.isNotEmpty?_text(existingId,'Khách hàng',max:100):_text(payload['newCounterpartyId'],'Mã khách mới',max:100);
    final partyRef=root.collection('customers').doc(partyId);
    final newName=newParty==null?'':_text(newParty['name'],'Tên khách hàng',max:120);
    final phone='${newParty?['phone']??''}'.trim();
    if(phone.length>240)throw StateError('Số điện thoại quá dài.');
    final requestKey=jsonEncode({'revision':expectedRevision,'party':partyId,'name':newName,'phone':phone,'lines':lines,'paid':paid,'discount':discount,'surcharge':surcharge,'at':at.toUtc().toIso8601String(),'note':note});
    await FamilyServer.runTransaction<void>((tx) async {
      checkSession();
      final prior=await tx.get(audit);
      if(prior.exists){
        if(prior.data()?['requestKey']==requestKey&&prior.data()?['createdBy']==actor)return;
        throw StateError('Lần sửa này đã được lưu. Hãy mở lại đơn.');
      }
      final order=(await tx.get(ref)).data();
      if(order==null||order['kind']!='sale'||order['status']!='pending')throw StateError('Đơn đã giao, đã hủy hoặc không còn tồn tại.');
      if(_int(order['revision']??0,'Phiên bản đơn')!=expectedRevision)throw StateError('Đơn đã được người khác sửa. Hãy thoát và mở lại.');
      if((await tx.get(posted)).exists)throw StateError('Đơn đã ghi sổ, không thể sửa.');
      final party=(await tx.get(partyRef)).data();
      if(party==null&&(existingId.isNotEmpty||newParty==null))throw StateError('Không tìm thấy khách hàng.');
      if(party!=null&&existingId.isEmpty)throw StateError('Mã khách mới đã được sử dụng. Mở lại đơn.');
      final products=<String,Map<String,dynamic>>{};
      final available=<String,int>{};
      for(final l in lines){
        final id=l['productId'] as String;
        if(!products.containsKey(id)){
          products[id]=(await tx.get(root.collection('products').doc(id))).data()??(throw StateError('Không tìm thấy mặt hàng $id'));
          final stock=(await tx.get(root.collection('stock').doc(id))).data();
          available[id]=availableStock(stock??{},excluding:orderId);
        }
        _validateProductLine(l,products[id]!);
      }
      final demand=saleDemandByProduct(lines);
      requireSaleStock(demand,available,name:(id)=>'${products[id]!['name']??id}',unit:(id)=>'${products[id]!['baseUnit']??''}');
      await _reserve(tx,(pid)=>root.collection('stock').doc(pid),orderId,demand,(order['lines'] as List).map((l)=>l['productId'] as String));
      final cooked=lines.map((l)=>{...l,'productName':products[l['productId']]!['name']}).toList();
      checkSession();
      if(party==null)tx.set(partyRef,{'name':newName,'phone':phone,'address':'','group':customerGroup(newParty),'createdAt':serverStamp,'createdBy':actor});
      tx.update(ref,{'counterpartyId':partyId,'counterpartyName':party?['name']??newName,
        'counterpartyPhone':party?['phone']??phone,'counterpartyAddress':party?['address']??'', 'counterpartyGroup':customerGroup(party??newParty),
        'lines':cooked,'reservationVersion':1,'grossVnd':gross,'surchargeVnd':surcharge,'discountVnd':discount,'paidVnd':paid,'scheduledAt':Timestamp.fromDate(at.toUtc()),
        'deliveryNote':note,'reminderSent':false,'overdueSent':false,'revision':expectedRevision+1,
        'editedBy':actor,'editedAt':serverStamp});
      tx.set(_doc('notifications', audit.id), _notice('Đã sửa đơn bán', '${party?['name']??newName}', 'saleEdited', orderId));
      tx.set(audit,{'kind':'saleEditAudit','status':'audit','relatedId':orderId,'revision':expectedRevision+1,
        'beforeOrder':order,'requestKey':requestKey,'createdBy':actor,'createdAt':serverStamp});
    });
  }

  static void _checkSaleActionRevision(Map<String,dynamic> order,int? expectedRevision){
    if(order['kind']=='sale'&&_int(order['revision']??0,'Phiên bản đơn')!=(expectedRevision??0)){
      throw StateError('SALE_REVISION_CONFLICT: Đơn đã thay đổi. Bỏ thao tác cũ, mở lại đơn và xác nhận theo nội dung mới.');
    }
  }

  static Future<Map<String, dynamic>> confirmOrder(String orderId, {int? expectedRevision, int deliveryPaidVnd = 0, String deliveryMethod = "cash", String deliveryFund = "self"}) async {
    final actor = uid;
    final hid = household;
    DocumentReference<Map<String, dynamic>> scopedDoc(String collectionName, String docId) =>
        db.collection('households').doc(hid).collection(collectionName).doc(docId);
    void checkSession() {
      if (CloudSync.instance.currentUser?.uid != actor || CloudSync.instance.householdId != hid) {
        throw StateError('Phiên đăng nhập đã thay đổi; giữ phiếu để đồng bộ lại.');
      }
    }

    final orderRef = scopedDoc('orders', orderId);
    return FamilyServer.runTransaction((tx) async {
      checkSession();
      final orderSnap = await tx.get(orderRef);
      if (!orderSnap.exists) throw StateError('Không tìm thấy phiếu.');
      final o = orderSnap.data()!;
      if (o['status'] == 'confirmed') {
        if(o['kind']=='sale' && deliveryPaidVnd>0 &&
          (o['confirmedBy']!=actor || (o['deliveryPaidVnd']??0)!=deliveryPaidVnd ||
          (o['deliveryPaymentMethod']??'cash')!=deliveryMethod || (o['deliveryFund']??'self')!=deliveryFund)) {
          throw StateError('DELIVERY_PAYMENT_CONFLICT: Đơn đã giao. Tiền thu khác yêu cầu này; hãy đối chiếu công nợ và sổ quỹ, không ghi lại khoản đã thu.');
        }
        return {'id': orderId, 'alreadyConfirmed': true};
      }
      if (o['status'] != 'pending')
        throw StateError('Phiếu đã hủy hoặc không còn chờ xác nhận.');
      _checkSaleActionRevision(o,expectedRevision);
      final lines = (o['lines'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final productIds = lines.map((l) => '${l['productId']}').toSet().toList()
        ..sort();
      final productRefs = productIds.map((id) => scopedDoc('products', id)).toList();
      final stockRefs = productIds.map((id) => scopedDoc('stock', id)).toList();
      final balanceRef = scopedDoc('balances',
          '${o['kind'] == 'purchase' ? 'supplier' : 'customer'}_${o['counterpartyId']}');
      final docRef = scopedDoc('documents', '${orderId}_posted');
      final noticeRef = scopedDoc('notifications', '${orderId}_confirmed');
      final productSnaps = await Future.wait(productRefs.map(tx.get));
      final stockSnaps = await Future.wait(stockRefs.map(tx.get));
      final balanceSnap = await tx.get(balanceRef);
      final partyAtDelivery = o['kind']=='sale'
          ? (await tx.get(scopedDoc('customers','${o['counterpartyId']}'))).data() : null;
      final deliveryGroup=activeCustomerGroup(partyAtDelivery,o);
      final docSnap = await tx.get(docRef);
      if (docSnap.exists)
        throw StateError(
            'Phiếu đã được ghi sổ nhưng chưa cập nhật trạng thái. Hãy tải lại.');
      final ps = <String, Map<String, dynamic>>{};
      final stock = <String, Map<String, dynamic>>{};
      for (var i = 0; i < productIds.length; i++) {
        ps[productIds[i]] = productSnaps[i].data() ??
            (throw StateError('Không tìm thấy mặt hàng ${productIds[i]}'));
        final s = stockSnaps[i].data() ?? {};
        stock[productIds[i]] = {
          'qtyMilli': s['qtyMilli'] ?? 0,
          'valueVnd': s['valueVnd'] ?? 0,
          'version': s['version'] ?? 0,
          'holds': _holds(s)
        };
      }
      for (final l in lines) {
        _validateProductLine(l, ps[l['productId']]!);
      }
      final kind = '${o['kind']}';
      final surcharge = kind == 'sale' ? _int(o['surchargeVnd']??0,'Phụ thu') : 0;
      final priorPaid = _int(o['paidVnd'] ?? 0, 'Tiền thanh toán');
      final extraPaid = _int(deliveryPaidVnd, 'Tiền thu khi giao');
      if (extraPaid < 0 || (kind != 'sale' && extraPaid != 0) || !['cash','bank'].contains(deliveryMethod) || !['self','other'].contains(deliveryFund)) throw StateError('Thông tin thu tiền không hợp lệ.');
      final paid = orderGross([priorPaid, extraPaid]),
          fee = _int(o['feeVnd'] ?? 0, 'Chi phí'),
          discount = _int(o['discountVnd'] ?? 0, 'Chiết khấu');
      var gross = 0, cogs = 0;
      final itemRows = <Map<String, dynamic>>[];
      if (kind == 'sale') {
        final demand=saleDemandByProduct(lines);
        requireSaleStock(demand,{for(final e in stock.entries)e.key:availableStock(e.value,excluding:orderId)},
          name:(id)=>'${ps[id]!['name']??id}',unit:(id)=>'${ps[id]!['baseUnit']??''}');
        for(final s in stock.values) { (s['holds'] as Map).remove(orderId); }
        for (final l in lines) {
          final s = stock[l['productId']]!;
          final qty = s['qtyMilli'] as int,
              value = s['valueVnd'] as int,
              sold = l['baseMilli'] as int;
          final cost = sold == qty ? value : (value * sold / qty).round();
          s['qtyMilli'] = qty - sold;
          s['valueVnd'] = value - cost;
          s['version'] = (s['version'] as int) + 1;
          gross += l['total'] as int;
          cogs += cost;
          itemRows.add({...l, 'cogsVnd': cost});
        }
        if (discount > gross || paid > orderGross([gross - discount, surcharge]))
          throw StateError('Tiền thu vượt tổng tiền bán.');
      } else {
        final sum = lines.fold<int>(0, (s, l) => s + (l['total'] as int));
        if (sum <= 0) throw StateError('Giá trị nhập phải lớn hơn 0.');
        final discounts=purchaseDiscountParts(lines.map((l)=>l['total'] as int).toList(),discount);
        var allocated = 0;
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i], s = stock[l['productId']]!;
          final feePart = i == lines.length - 1
              ? fee - allocated
              : (fee * (l['total'] as int) ~/ sum);
          allocated += feePart;
          s['qtyMilli'] = (s['qtyMilli'] as int) + (l['baseMilli'] as int);
          s['valueVnd'] =
              (s['valueVnd'] as int) + (l['total'] as int) + feePart - discounts[i];
          s['version'] = (s['version'] as int) + 1;
          gross += l['total'] as int;
          itemRows.add({...l, 'allocatedFeeVnd': feePart,'allocatedDiscountVnd':discounts[i]});
        }
        if (paid > gross + fee - discount)
          throw StateError('Tiền trả vượt tổng tiền nhập.');
      }
      final due = kind == 'sale' ? orderGross([gross - discount,surcharge]) - paid : gross + fee - discount - paid;
      final oldBalance =
          _int(balanceSnap.data()?['balanceVnd'] ?? 0, 'Công nợ');
      final newBalance = oldBalance + due;
      if (newBalance < 0) throw StateError('Công nợ không hợp lệ.');
      checkSession();
      for (final id in productIds) tx.set(scopedDoc('stock', id), stock[id]!);
      // A confirmed purchase establishes the current sale price and last buy cost.
      // Keep all transaction reads above this point to satisfy Firestore transactions.
      if (kind == 'purchase') {
        final productUpdates = _purchasePriceUpdates(lines);
        for (final entry in productUpdates.entries) {
          if (entry.value.isNotEmpty) {
            tx.set(scopedDoc('products', entry.key), entry.value,
                SetOptions(merge: true));
          }
        }
      }
      tx.set(
          balanceRef,
          {'balanceVnd': newBalance, 'updatedAt': serverStamp},
          SetOptions(merge: true));
      tx.set(docRef, {
        'kind': kind,
        'counterpartyId': o['counterpartyId'],
        if (kind=='sale') 'counterpartyGroup':deliveryGroup,
        'relatedId': orderId,
        'lines': itemRows,
        'feeVnd': fee,
        'surchargeVnd': surcharge,
        'discountVnd': discount,
        'paidVnd': paid,
        if (kind == 'sale') 'deliveryPaidVnd': extraPaid,
        if (kind == 'sale') 'advancePaidVnd': priorPaid,
        if (kind == 'sale') 'advanceRecordedBy': o['createdBy'],
        if (kind == 'sale') 'deliveryPaymentMethod': deliveryMethod,
        if (kind == 'sale') 'deliveryFund': deliveryFund,
        'dueVnd': due,
        'returnedMilli': <String, int>{},
        'status': 'posted',
        'stockVersions': {
          for (final id in productIds) id: stock[id]!['version']
        },
        'createdBy': actor,
        'createdAt': serverStamp,
        'summary': {
          'grossVnd': gross,
          'cogsVnd': cogs,
          'paidVnd': paid,
          'receivableDelta': kind == 'sale' ? due : 0,
          'payableDelta': kind == 'purchase' ? due : 0
        }
      });
      tx.update(orderRef, {
        'status': 'confirmed',
        if (kind == 'sale') 'deliveryConfirmed': true,
        if (kind == 'sale') 'counterpartyGroup': deliveryGroup,
        if (kind == 'sale') 'paidVnd': paid,
        if (kind == 'sale') 'deliveryPaidVnd': extraPaid,
        if (kind == 'sale') 'deliveryPaymentMethod': deliveryMethod,
        if (kind == 'sale') 'deliveryFund': deliveryFund,
        'confirmedBy': actor,
        'confirmedAt': serverStamp,
        'documentId': docRef.id
      });
      tx.set(
          noticeRef,
          _notice(
              kind == 'purchase'
                  ? 'Đã xác nhận nhập hàng'
                  : 'Đã xác nhận bán/giao hàng',
              '${o['counterpartyName']}: $gross đ',
              'orderConfirmed',
              orderId));
      return {'id': orderId, 'status': 'confirmed', 'documentId': docRef.id};
    });
  }

  static Future<Map<String, dynamic>> cancelOrder(String id, {int? expectedRevision}) async {
    final actor = uid;
    final hid = household;
    DocumentReference<Map<String, dynamic>> scopedDoc(String collectionName, String docId) =>
        db.collection('households').doc(hid).collection(collectionName).doc(docId);
    void checkSession() {
      if (CloudSync.instance.currentUser?.uid != actor || CloudSync.instance.householdId != hid) {
        throw StateError('Phiên đăng nhập đã thay đổi; giữ phiếu để đồng bộ lại.');
      }
    }

    final ref = scopedDoc('orders', id),
        notice = scopedDoc('notifications', '${id}_cancelled');
    return FamilyServer.runTransaction((tx) async {
      checkSession();
      final s = await tx.get(ref);
      if (s.exists && s.data()?['status'] == 'cancelled') {
        return {'id': id, 'status': 'cancelled', 'alreadyCancelled': true};
      }
      if (!s.exists || s.data()?['status'] != 'pending')
        throw StateError('Chỉ hủy được phiếu đang chờ.');
      _checkSaleActionRevision(s.data()!,expectedRevision);
      if(s.data()?['kind']=='sale') await _reserve(tx,(pid)=>scopedDoc('stock',pid),id,{},(s.data()!['lines'] as List).map((l)=>l['productId'] as String));
      checkSession();
      tx.update(ref, {
        'status': 'cancelled',
        'cancelledBy': actor,
        'cancelledAt': serverStamp
      });
      tx.set(notice,
          _notice('Phiếu đã hủy', 'Mã phiếu $id', 'orderCancelled', id));
      return {'id': id, 'status': 'cancelled'};
    });
  }

  static Future<void> markNotificationRead(String id) async {
    await _doc('notifications', id).update({
      'readBy': FieldValue.arrayUnion([uid])
    });
  }

  /// A receipt is queued as an intent offline. Allocate it against the latest
  /// server debt, oldest open invoice first, when connectivity is restored.
  static void _validateSettlementRetry(Map<String,dynamic> row,String kind,String party,int paid,String actor){
    if(row['status']!='posted'||row['kind']!=kind||row['counterpartyId']!=party||row['paidVnd']!=paid||row['createdBy']!=actor){
      throw StateError('Mã phiếu đã được sử dụng với dữ liệu khác. Kiểm tra lịch sử trước khi ghi lại.');
    }
  }

  static Future<Map<String, dynamic>> recordSettlement(
      Map<String, dynamic> payload) async {
    final actor=uid, hid=household;
    void checkSession(){if(uid!=actor||household!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');}
    final receiptId = _text(payload['idempotencyKey'], 'Mã phiếu', max: 100);
    final kind = _text(payload['kind'], 'Loại thanh toán', max: 20);
    if (!['collect', 'paySupplier'].contains(kind)) {
      throw StateError('Loại phiếu thu/trả không hợp lệ.');
    }
    final party =
        _text(payload['counterpartyId'], 'Khách hàng/nhà cung cấp', max: 100);
    final amount = _int(payload['amountVnd'], 'Số tiền', min: 1);
    final documents=db.collection('households').doc(hid).collection('documents');
    final prior=await documents.doc(receiptId).get(const GetOptions(source:Source.server));
    checkSession();
    if(prior.exists){
      _validateSettlementRetry(prior.data()!,kind,party,amount,actor);
      return {'id':receiptId,...prior.data()!,'alreadyPosted':true};
    }
    final expectedKind = kind == 'collect' ? 'sale' : 'purchase';
    final docs = await documents
        .where('counterpartyId', isEqualTo: party)
        .get(const GetOptions(source: Source.server));
    final open = docs.docs.where((doc) {
      final row = doc.data();
      return row['status'] == 'posted' &&
          row['kind'] == expectedKind &&
          ((row['dueVnd'] as num?)?.toInt() ?? 0) > 0;
    }).toList()
      ..sort((a, b) {
        final at =
            (a.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        final bt =
            (b.data()['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
        final cmp=at.compareTo(bt);
        return cmp==0?a.id.compareTo(b.id):cmp;
      });
    var remaining = amount;
    final allocations = <Map<String, dynamic>>[];
    for (final doc in open) {
      if (remaining == 0) break;
      final due = (doc.data()['dueVnd'] as num?)?.toInt() ?? 0;
      final part = remaining < due ? remaining : due;
      allocations.add({'id': doc.id, 'amountVnd': part});
      remaining -= part;
    }
    if (remaining > 0) {
      throw StateError(
          'SETTLEMENT_LIMIT: Công nợ trực tuyến còn thấp hơn số tiền đã nhập. Số tiền chênh lệch: $remaining đ.');
    }
    if (allocations.length > 100) {
      throw StateError(
          'SETTLEMENT_LIMIT: Khoản này cần phân bổ vào hơn 100 phiếu; hãy chia thành nhiều phiếu thu/trả.');
    }
    checkSession();
    return _postLedger({...payload, 'paidVnd':amount, 'allocations': allocations});
  }

  static Future<Map<String, dynamic>> operationStatus(String key) async {
    final s = await _doc('documents', key)
        .get(const GetOptions(source: Source.server));
    return s.exists ? {'id': s.id, ...s.data()!} : {};
  }

  static Future<void> changeCustomerGroup(String id,String expected,String next) async {
    final ref=_doc('customers',id);
    final actor=uid,hid=household;
    await FamilyServer.runTransaction((tx)async{
      if(uid!=actor||household!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      final customer=(await tx.get(ref)).data();
      if(customer==null)throw StateError('Khách không còn trong danh mục.');
      final group=resolveCustomerGroup(customer,expected,next);
      if(group!=customerGroup(customer)||!customer.containsKey('group')){
        tx.update(ref,{'group':group,'updatedAt':serverStamp});
      }
    });
  }

  static Future<void> master(
      String kind, String id, Map<String, dynamic> data, {bool requireExisting=false,String? expectedCustomerGroup}) async {
    if (!['products', 'customers', 'suppliers'].contains(kind))
      throw ArgumentError('Danh mục không hợp lệ');
    final name = _text(data['name'], 'Tên', max: 120);
    final body = <String, dynamic>{'name': name};
    if (kind == 'products') {
      body.addAll({
        'baseUnit': _text(data['baseUnit'] ?? 'kg', 'Đơn vị chuẩn', max: 30),
        'category': (data['category'] ?? 'Khác').toString(),
        'units': Map<String, dynamic>.from((data['units'] as Map?) ?? const {})
      });
      if(data['wholesaleVnd']!=null) body['wholesaleConfigured']=true;
      for (final f in ['retailVnd', 'wholesaleVnd','retailThresholdMilli','retailThresholdVnd']) {
        if (data[f] != null) body[f] = _int(data[f], f);
      }
    } else {
      if(kind=='customers' && data.containsKey('group'))body['group']=_text(customerGroup(data),'Nhóm khách',max:60);
      for (final f in ['phone', 'address', 'gender', 'work']) {
        if (data[f] != null) body[f] = '${data[f]}';
      }
    }
    final ref = _doc(kind, id);
    final actor=uid;
    await FamilyServer.runTransaction<bool>((tx) async {
      final old = await tx.get(ref);
      if(requireExisting&&!old.exists)throw StateError('Đối tác đã bị xóa; tải lại danh sách.');
      final updateBody=Map<String,dynamic>.of(body);
      if(kind=='customers'&&old.exists&&expectedCustomerGroup!=null&&updateBody.containsKey('group')){
        final requested=customerGroup(updateBody);
        if(requested==expectedCustomerGroup)updateBody.remove('group');
        else updateBody['group']=resolveCustomerGroup(old.data()!,expectedCustomerGroup,requested);
      }
      if (kind == 'products' &&
          old.exists &&
          old.data()?['baseUnit'] != body['baseUnit'])
        throw StateError(
            'Không thể đổi đơn vị chuẩn sau khi đã dùng mặt hàng.');
      tx.set(ref, {...updateBody, 'updatedAt': serverStamp},
          SetOptions(merge: true));
      return true;
    });
  }

  /// Create a missing catalog item from a purchase draft, or reuse the exact
  /// existing name. No stock/debt/cash is posted here. The household transaction
  /// marker serializes competing catalog writes; the lookup is done on each
  /// retry after reading that marker so two phones cannot create the same name
  /// through this route. Existing catalog records are never overwritten.
  static Future<QuickProductResult> createProductForPurchase({
    required String expectedHousehold, required String expectedActor,
    required String id, required String name, required String category, required String unit,
  }) async {
    FamilyServer.session(expectedHousehold, expectedActor);
    final cleanName = _text(name,'Tên hải sản',max:120);
    final cleanCategory = _text(category,'Nhóm',max:120);
    final cleanUnit = _text(unit,'Đơn vị chuẩn',max:30);
    final key = productNameKey(cleanName);
    final ref = FamilyServer.root(expectedHousehold).collection('products');
    final target = ref.doc(_text(id,'Mã mặt hàng',max:100));
    return FamilyServer.runTransaction<QuickProductResult>((tx) async {
      FamilyServer.session(expectedHousehold,expectedActor);
      final all = await ref.get(const GetOptions(source:Source.server));
      FamilyServer.session(expectedHousehold,expectedActor);
      final matches = all.docs.where((d)=>productNameKey('${d.data()['name']??''}')==key).toList();
      if(matches.length>1)throw StateError('Có nhiều mặt hàng trùng tên. Hủy và chọn đúng mặt hàng trong danh mục.');
      if(matches.isNotEmpty){
        final existing=await tx.get(matches.single.reference);
        final data=existing.data();
        if(data==null||productNameKey('${data['name']??''}')!=key)throw StateError('Danh mục vừa thay đổi. Hãy thử lại.');
        if(productNameKey('${data['baseUnit']??''}')!=productNameKey(cleanUnit)){
          throw StateError('Tên này đã có với đơn vị ${data['baseUnit']??''}. Chọn đúng đơn vị hoặc đặt tên phân biệt.');
        }
        return QuickProductResult(existing.id,data,created:false);
      }
      final old=await tx.get(target);
      if(old.exists)throw StateError('Mã danh mục đã dùng. Kiểm tra tên và mở lại hộp thêm.');
      final data=<String,dynamic>{
        'name':cleanName,'category':cleanCategory,'baseUnit':cleanUnit,
        'units':<String,dynamic>{},
      };
      tx.set(target,{...data,'updatedAt':serverStamp});
      return QuickProductResult(target.id,data,created:true);
    });
  }

  /// Create a supplier only in the existing shared catalog. An unchanged
  /// request can be retried with the same ID without overwriting any record.
  static Future<Map<String,String>> createSupplierForPurchase({
    required String expectedHousehold, required String expectedActor,
    required String id, required String name, required String phone, required String address,
  }) async {
    FamilyServer.session(expectedHousehold,expectedActor);
    final cleanName=_text(name,'Tên nhà cung cấp',max:120);
    if(phone.length>240||address.length>300)throw StateError('Thông tin nhà cung cấp quá dài.');
    final cleanPhone=contactPhones(phone).join(' / '),cleanAddress=address.trim();
    if(cleanPhone.length>240)throw StateError('Số điện thoại quá dài.');
    final ref=FamilyServer.root(expectedHousehold).collection('suppliers');
    final target=ref.doc(_text(id,'Mã nhà cung cấp',max:100));
    final data=<String,String>{'name':cleanName,'phone':cleanPhone,'address':cleanAddress};
    return FamilyServer.runTransaction<Map<String,String>>((tx)async{
      FamilyServer.session(expectedHousehold,expectedActor);
      final old=await tx.get(target);
      if(old.exists){
        final row=old.data()!;
        if(data.entries.every((e)=>row[e.key]==e.value))return {'id':target.id,...data};
        throw StateError('Mã nhà cung cấp đã lưu với thông tin khác. Hãy mở lại danh sách để chọn.');
      }
      // Read after the shared transaction marker; a competing master write
      // forces a retry. Never silently merge distinct suppliers by name.
      final all=await ref.get(const GetOptions(source:Source.server));
      FamilyServer.session(expectedHousehold,expectedActor);
      final duplicate=all.docs.where((d){
        final row=d.data(), existingPhone='${d.data()['phone']??''}';
        final sameName=productNameKey('${row['name']??''}')==productNameKey(cleanName);
        final sharedPhone=contactsSharePhone(existingPhone,cleanPhone);
        final sameAddress=productNameKey('${row['address']??''}')==productNameKey(cleanAddress);
        return sharedPhone||(sameName&&sameAddress&&
            (existingPhone.trim().isEmpty||cleanPhone.isEmpty||existingPhone==cleanPhone));
      }).toList();
      if(duplicate.isNotEmpty){
        throw StateError('Có nhà cung cấp tương tự: ${duplicate.map((d)=>d.data()['name']??d.id).take(3).join(', ')}. Hủy để kiểm tra và chọn nhà cung cấp đã có. Nếu là đối tác khác dùng chung số, thêm trong Danh mục.');
      }
      tx.set(target,{...data,'updatedAt':serverStamp});
      return {'id':target.id,...data};
    });
  }

  /// Update prices only; never overwrite a concurrent product edit.
  static Future<void> updateProductPrices({required String householdId,required String actor,
    required String id,required int retail,required int wholesale,required Map<String,dynamic> expected})async{
    FamilyServer.session(householdId,actor);
    _int(retail,'Giá lẻ');_int(wholesale,'Giá sỉ');
    final ref=FamilyServer.root(householdId).collection('products').doc(id);
    await FamilyServer.runTransaction<bool>((tx)async{
      FamilyServer.session(householdId,actor);
      final old=(await tx.get(ref)).data();
      if(old==null)throw StateError('Mặt hàng không còn tồn tại.');
      for(final k in ['retailVnd','wholesaleVnd','wholesaleConfigured','retailThresholdMilli','retailThresholdVnd']){
        if(old[k]!=expected[k])throw StateError('Giá đã thay đổi trên máy khác. Mở lại bảng giá.');
      }
      tx.update(ref,{'retailVnd':retail,'wholesaleVnd':wholesale,'wholesaleConfigured':true,'updatedAt':serverStamp});
      return true;
    });
  }

  /// One posted personal-use/gift voucher, independent of sales and cash.
  static Future<Map<String,dynamic>> recordInternalUse({
    required String householdId,required String actor,required String id,
    required String productId,required String unit,required int quantityMilli,
    required String reason,required String note,
  })async{
    FamilyServer.session(householdId,actor);
    final key=_text(id,'Mã phiếu',max:100),pid=_text(productId,'Mặt hàng',max:100);
    final q=_int(quantityMilli,'Số lượng',min:1);
    if(!internalUseReasons.contains(reason)||note.length>300)throw StateError('Lý do hoặc ghi chú không hợp lệ.');
    final root=FamilyServer.root(householdId),doc=root.collection('documents').doc(key);
    final stock=root.collection('stock').doc(pid),product=root.collection('products').doc(pid);
    final request=jsonEncode([pid,unit,q,reason,note.trim()]);
    return FamilyServer.runTransaction<Map<String,dynamic>>((tx)async{
      FamilyServer.session(householdId,actor);
      final previous=(await tx.get(doc)).data();
      if(previous!=null){
        if(previous['kind']=='internalUse'&&previous['status']=='posted'&&previous['createdBy']==actor&&previous['requestKey']==request)return previous;
        throw StateError('Mã phiếu đã sử dụng. Kiểm tra sổ chứng từ.');
      }
      final p=(await tx.get(product)).data(),old=(await tx.get(stock)).data();
      if(p==null||p['baseUnit']!=unit||old==null)throw const InternalUseRejected('Mặt hàng hoặc đơn vị đã thay đổi, hãy chọn lại.');
      final physical=_int(old['qtyMilli'],'Tồn kho'),value=_int(old['valueVnd'],'Giá trị tồn');
      final available=availableStock(old);
      if(q>available)throw InternalUseRejected('Tồn có thể sử dụng của ${p['name']} chỉ còn ${stockQuantity(available<0?0:available)} $unit.');
      final cost=internalUseCost(value,physical,q,available);
      final record=<String,dynamic>{
        'kind':'internalUse','status':'posted','createdBy':actor,'createdAt':serverStamp,
        'requestKey':request,'reason':reason,'note':note.trim(),'inventoryValueRemovedVnd':cost,
        'lines':[{'productId':pid,'productName':p['name']??pid,'unit':unit,'quantityMilli':q,'factorMilli':1000,'baseMilli':q,'cogsVnd':cost}],
      };
      tx.update(stock,{'qtyMilli':physical-q,'valueVnd':value-cost,'version':_int(old['version']??0,'Phiên bản tồn')+1,'holds':_holds(old),'updatedAt':serverStamp});
      tx.set(doc,record);
      tx.set(root.collection('notifications').doc('${key}_created'),
        _notice('Xuất dùng / biếu tặng','${p['name']} · ${stockQuantity(q)} $unit','internalUseRecorded',key));
      return record;
    });
  }

  /// Delete a master record only when no order, posted receipt, legacy entry,
  /// or remaining stock refers to it. Keep a clear reason for the UI to show.
  static Future<void> deleteMasterItem(String kind, String id) async {
    if (!['products', 'customers', 'suppliers'].contains(kind)) {
      throw ArgumentError('Danh mục không hợp lệ.');
    }
    final target = _doc(kind, id);
    final current = await target.get(const GetOptions(source: Source.server));
    if (!current.exists) throw StateError('Mục này không còn tồn tại.');

    bool linesContain(
        Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
      for (final doc in docs) {
        final rows = doc.data()['lines'];
        if (rows is List &&
            rows.any((row) => row is Map && '${row['productId']}' == id))
          return true;
      }
      return false;
    }

    if (kind == 'products') {
      final stock =
          await _doc('stock', id).get(const GetOptions(source: Source.server));
      if (((stock.data()?['qtyMilli'] as num?)?.toInt() ?? 0) != 0) {
        throw StateError('Không thể xóa vì mặt hàng vẫn còn tồn kho.');
      }
      const server = GetOptions(source: Source.server);
      final orders = await collection('orders').get(server);
      final documents = await collection('documents').get(server);
      final legacy = await collection('entries').get(server);
      if (linesContain(orders.docs) ||
          linesContain(documents.docs) ||
          legacy.docs.any((doc) =>
              '${doc.data()['productId'] ?? ''}' == id ||
              linesContain([doc]))) {
        throw StateError(
            'Không thể xóa vì hải sản đã được dùng trong phiếu nhập hoặc bán.');
      }
      await FamilyServer.call('deleteFamilyMaster', {'kind':kind,'id':id});
      return;
    }

    final expectedKind = kind == 'customers' ? 'sale' : 'purchase';
    for (final collectionName in ['orders', 'documents', 'entries']) {
      final linked = await collection(collectionName)
          .where('counterpartyId', isEqualTo: id)
          .get(const GetOptions(source: Source.server));
      if (linked.docs.any((doc) {
        final data = doc.data();
        return data['kind'] == expectedKind || collectionName == 'entries';
      })) {
        throw StateError(kind == 'customers'
            ? 'Không thể xóa vì khách hàng đã có phiếu bán/thu tiền.'
            : 'Không thể xóa vì nhà cung cấp đã có phiếu nhập/trả tiền.');
      }
    }
    if (kind == 'customers') {
      final schedules = await collection('deliverySchedules')
          .where('customerIds', arrayContains: id)
          .get(const GetOptions(source: Source.server));
      if (schedules.docs.isNotEmpty) {
        throw StateError('Không thể xóa vì khách hàng đã có lịch giao hàng.');
      }
    }
    final balanceId = '${kind == 'customers' ? 'customer' : 'supplier'}_$id';
    final balance = await _doc('balances', balanceId)
        .get(const GetOptions(source: Source.server));
    if (((balance.data()?['balanceVnd'] as num?)?.toInt() ?? 0) != 0) {
      throw StateError('Không thể xóa vì đối tác vẫn còn công nợ.');
    }
    await FamilyServer.call('deleteFamilyMaster', {'kind':kind,'id':id});
  }

  static Future<Map<String, dynamic>> seedCatalog() async {
    return FamilyServer.call('seedCatalog', {});
  }

  static Future<Map<String, dynamic>> createDeliverySchedule(
      Map<String, dynamic> payload) async {
    final id = _text(payload['idempotencyKey'], 'Mã lịch', max: 100),
        ids = (payload['customerIds'] as List? ?? [])
            .map((e) => '$e')
            .toSet()
            .toList();
    if (ids.isEmpty || ids.length > 100)
      throw StateError('Chọn từ 1 đến 100 khách hàng.');
    final at = DateTime.tryParse('${payload['scheduledAt']}');
    if (at == null) throw StateError('Ngày giờ giao không hợp lệ.');
    final hours = _int(payload['remindHours'] ?? 1, 'Giờ nhắc');
    if (![0, 1, 2, 4, 12, 24].contains(hours))
      throw StateError('Khoảng nhắc không hợp lệ.');
    final customers = <String>[];
    for (final cid in ids) {
      final c = await _doc('customers', cid).get();
      if (!c.exists) throw StateError('Không tìm thấy khách hàng $cid');
      customers.add('${c.data()?['name'] ?? cid}');
    }
    final ref = _doc('deliverySchedules', id),
        notice = _doc('notifications', '${id}_created');
    return FamilyServer.runTransaction((tx) async {
      final old = await tx.get(ref);
      if (old.exists) return {'id': id, 'status': old.data()?['status']};
      tx.set(ref, {
        'customerIds': ids,
        'customerNames': customers,
        'scheduledAt': Timestamp.fromDate(at.toUtc()),
        'remindHours': hours,
        'note': '${payload['note'] ?? ''}',
        'status': 'pending',
        'reminderSent': false,
        'overdueSent': false,
        'createdBy': uid,
        'createdAt': serverStamp
      });
      tx.set(
          notice,
          _notice(
              'Đã lập lịch giao hàng',
              '${customers.join(', ')} · ${at.toLocal()}',
              'deliveryCreated',
              id));
      return {'id': id, 'status': 'pending'};
    });
  }

  static Future<void> updateDeliverySchedule(String id, String action) async {
    if (!['complete', 'cancel'].contains(action))
      throw StateError('Thao tác không hợp lệ.');
    final ref = _doc('deliverySchedules', id),
        notice = _doc('notifications', '${id}_$action');
    await FamilyServer.runTransaction<bool>((tx) async {
      final s = await tx.get(ref);
      if (!s.exists || s.data()?['status'] != 'pending')
        throw StateError('Lịch không còn chờ giao.');
      final status = action == 'complete' ? 'completed' : 'cancelled';
      tx.update(ref, {
        'status': status,
        'updatedBy': uid,
        'updatedAt': serverStamp
      });
      tx.set(
          notice,
          _notice(
              status == 'completed'
                  ? 'Đã hoàn thành lịch giao'
                  : 'Đã hủy lịch giao',
              (s.data()?['customerNames'] as List? ?? []).join(', '),
              status == 'completed' ? 'deliveryCompleted' : 'deliveryCancelled',
              id));
      return true;
    });
  }

  static Future<void> checkReminders() async {
    final now = DateTime.now();
    final query =
        await collection('orders').where('status', isEqualTo: 'pending').get();
    final deliveries = await collection('deliverySchedules')
        .where('status', isEqualTo: 'pending')
        .get();
    for (final snap in [...query.docs, ...deliveries.docs]) {
      final d = snap.data();
      final at = (d['scheduledAt'] as Timestamp?)?.toDate();
      if (at == null) continue;
      final late = !at.isAfter(now);
      final window = Duration(hours: (d['remindHours'] as num?)?.toInt() ?? 1);
      final soon = !late && at.difference(now) <= window;
      if (!late && !soon) continue;
      final delivery = snap.reference.parent.id == 'deliverySchedules';
      final mark = late ? 'overdueSent' : 'reminderSent';
      if (d[mark] == true) continue;
      final nref = _doc('notifications',
          '${snap.id}_${delivery ? 'delivery' : 'order'}_${late ? 'overdue' : 'soon'}');
      await FamilyServer.runTransaction<bool>((tx) async {
        final latest = await tx.get(snap.reference),
            notice = await tx.get(nref);
        if (!latest.exists ||
            latest.data()?['status'] != 'pending' ||
            latest.data()?[mark] == true ||
            notice.exists) return true;
        tx.set(
            nref,
            _notice(
                delivery
                    ? (late ? 'Lịch giao đã quá giờ' : 'Sắp đến giờ giao hàng')
                    : (late
                        ? 'Phiếu quá giờ, chưa xác nhận'
                        : 'Sắp đến giờ nhập/xuất hàng'),
                delivery
                    ? '${(d['customerNames'] as List? ?? []).join(', ')}: ${at.toLocal()}'
                    : '${d['counterpartyName']}: ${at.toLocal()}',
                delivery
                    ? (late ? 'deliveryOverdue' : 'deliveryDueSoon')
                    : (late ? 'orderOverdue' : 'orderDueSoon'),
                snap.id));
        tx.update(snap.reference, {mark: true});
        return true;
      });
    }
  }

  static Map<String, dynamic> _notice(
          String title, String body, String type, String id) =>
      {
        'type': type,
        'title': title,
        'body': body,
        'orderId': id,
        'readBy': <String>[],
        'createdBy': uid,
        'createdAt': serverStamp
      };
  static Future<Map<String, dynamic>> _postLedger(
      Map<String, dynamic> payload) async {
    final kind = _text(payload['kind'], 'Loại phiếu', max: 30);
    if (!['purchase', 'sale', 'collect', 'paySupplier'].contains(kind))
      throw StateError('Loại phiếu không hợp lệ.');
    final id = _text(payload['idempotencyKey'], 'Mã phiếu', max: 100);
    final party =
        _text(payload['counterpartyId'], 'Khách hàng/nhà cung cấp', max: 100);
    final paid =
        _int(payload['paidVnd'] ?? payload['amountVnd'] ?? 0, 'Số tiền');
    final surcharge = kind == 'sale' ? _int(payload['surchargeVnd']??0,'Phụ thu') : 0;
    final fee = _int(payload['feeVnd'] ?? 0, 'Chi phí'),
        discount = _int(payload['discountVnd'] ?? 0, 'Chiết khấu');
    if (kind == 'collect' || kind == 'paySupplier') {
      final actor=uid,hid=household;
      DocumentReference<Map<String,dynamic>> refFor(String name,String key)=>db.collection('households').doc(hid).collection(name).doc(key);
      void checkSession(){if(uid!=actor||household!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');}
      if(paid<=0)throw StateError('Số tiền phải lớn hơn 0.');
      final existingRef = refFor('documents', id),
          balRef = refFor('balances',
              '${kind == 'collect' ? 'customer' : 'supplier'}_$party'),
          partyRef = refFor(kind == 'collect' ? 'customers' : 'suppliers', party),
          noticeRef = refFor('notifications', '${id}_created');
      final allocations = (payload['allocations'] as List? ?? []).cast<Map>();
      if (allocations.isEmpty || allocations.length>100)
        throw StateError('Không có phiếu công nợ để phân bổ.');
      final allocationIds = allocations.map((a) => '${a['id']}').toSet();
      if (allocationIds.length != allocations.length)
        throw StateError('Một phiếu công nợ bị chọn lặp lại.');
      final generatedNo =
          '${kind == 'collect' ? 'PT' : 'PC'}-${id.substring(0, id.length < 8 ? id.length : 8).toUpperCase()}';
      final receiptNo =
          _text(payload['receiptNo'] ?? generatedNo, 'Số phiếu', max: 40);
      final method = _text(
          payload['paymentMethod'] ?? 'Tiền mặt', 'Hình thức thanh toán',
          max: 40);
      final note = '${payload['note'] ?? ''}'.trim();
      return FamilyServer.runTransaction((tx) async {
        checkSession();
        final exists = await tx.get(existingRef);
        if (exists.exists) {
          _validateSettlementRetry(exists.data()!,kind,party,paid,actor);
          return {
            'id': id,
            'alreadyPosted': true,
            'paidVnd': (exists.data()?['paidVnd'] as num?)?.toInt() ?? paid,
            'remainingBalanceVnd':
                (exists.data()?['remainingBalanceVnd'] as num?)?.toInt() ?? 0,
            'receiptNo': exists.data()?['receiptNo'] ?? receiptNo,
          };
        }
        final bal = await tx.get(balRef), counterparty = await tx.get(partyRef);
        if (!counterparty.exists)
          throw StateError('Không tìm thấy khách hàng/nhà cung cấp.');
        final docs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        for (final a in allocations) {
          final ref = refFor('documents', '${a['id']}');
          docs[ref.id] = await tx.get(ref);
        }
        final total = allocations.fold<int>(
            0, (s, a) => s + _int(a['amountVnd'], 'Phân bổ', min: 1));
        if (total != paid)
          throw StateError('Tổng phân bổ khác số tiền thu/chi.');
        var current = _int(bal.data()?['balanceVnd'] ?? 0, 'Công nợ');
        if (current < paid) throw StateError('SETTLEMENT_LIMIT: Số tiền vượt công nợ hiện tại.');
        for (final a in allocations) {
          final snap = docs['${a['id']}']!;
          final x = snap.data();
          if (!snap.exists ||
              x?['counterpartyId'] != party ||
              x?['kind'] != (kind == 'collect' ? 'sale' : 'purchase') ||
              x?['status'] != 'posted')
            throw StateError('Phiếu công nợ không hợp lệ.');
          final n = _int(a['amountVnd'], 'Phân bổ', min: 1),
              due = _int(x?['dueVnd'], 'Còn nợ');
          if (n > due)
            throw StateError('Phân bổ vượt nợ của phiếu ${snap.id}.');
        }
        checkSession();
        final before=current;
        for (final a in allocations) {
          final ref = refFor('documents', '${a['id']}'),
              x = docs['${a['id']}']!.data()!;
          tx.update(ref, {
            'dueVnd': (x['dueVnd'] as num).toInt() - (a['amountVnd'] as int),
            'updatedAt': serverStamp
          });
        }
        current -= paid;
        tx.set(
            balRef,
            {'balanceVnd': current, 'updatedAt': serverStamp},
            SetOptions(merge: true));
        tx.set(existingRef, {
          'kind': kind,
          'counterpartyId': party,
          'counterpartyName': counterparty.data()?['name'] ?? '',
          'receiptNo': receiptNo,
          'paymentMethod': method,
          'note': note,
          'allocations': allocations,
          'paidVnd': paid,
          'previousBalanceVnd':before,
          'remainingBalanceVnd': current,
          'status': 'posted',
          'createdAt': serverStamp,
          'createdBy': actor
        });
        tx.set(
            noticeRef,
            _notice(
              kind == 'collect'
                  ? 'Đã thu tiền khách'
                  : 'Đã trả tiền nhà cung cấp',
              '${counterparty.data()?['name'] ?? ''}: $paid đ · phiếu $receiptNo',
              kind == 'collect' ? 'paymentReceived' : 'supplierPaid',
              id,
            ));
        return {
          'id': id,
          'paidVnd': paid,
          'remainingBalanceVnd': current,
          'receiptNo': receiptNo,
          'alreadyPosted': false
        };
      });
    }
    final lines = _normalizeLines(payload['lines'])['lines']
        as List<Map<String, dynamic>>;
    final products = <String, Map<String, dynamic>>{};
    for (final l in lines) {
      products[l['productId']] ??= await _productData(l['productId']);
      _validateProductLine(l, products[l['productId']]!);
    }
    final ids = lines.map((l) => l['productId'] as String).toSet().toList()
      ..sort();
    final refs = ids.map((i) => _doc('stock', i)).toList(),
        pref = ids.map((i) => _doc('products', i)).toList();
    final bref = _doc('balances',
            '${kind == 'purchase' ? 'supplier' : 'customer'}_$party'),
        dref = _doc('documents', id);
    final partyRef =
        _doc(kind == 'purchase' ? 'suppliers' : 'customers', party);
    final gross = lines.fold<int>(0, (s, l) => s + (l['total'] as int));
    return FamilyServer.runTransaction((tx) async {
      final old = await tx.get(dref);
      if (old.exists)
        return {'id': id, 'alreadyPosted': true, ...?old.data()?['summary']};
      final ps = await Future.wait(pref.map(tx.get)),
          ss = await Future.wait(refs.map(tx.get));
      final bal = await tx.get(bref), p = await tx.get(partyRef);
      if (!p.exists)
        throw StateError('Không tìm thấy khách hàng/nhà cung cấp.');
      final stock = <String, Map<String, dynamic>>{};
      for (var i = 0; i < ids.length; i++) {
        final s = ss[i].data() ?? {};
        stock[ids[i]] = {
          'qtyMilli': s['qtyMilli'] ?? 0,
          'valueVnd': s['valueVnd'] ?? 0,
          'version': s['version'] ?? 0,
          'holds': _holds(s)
        };
      }
      var cogs = 0;
      final itemRows = <Map<String, dynamic>>[];
      if (kind == 'sale') {
        requireSaleStock(saleDemandByProduct(lines),{for(final e in stock.entries)e.key:availableStock(e.value)},name:(id)=>id,unit:(id)=>'');
        for (final l in lines) {
          final s = stock[l['productId']]!;
          final q = s['qtyMilli'] as int, b = l['baseMilli'] as int;
          if (q < b)
            throw StateError(
                'Không đủ tồn kho: ${products[l['productId']]!['name']}');
        }
        for (final l in lines) {
          final s = stock[l['productId']]!,
              q = s['qtyMilli'] as int,
              b = l['baseMilli'] as int,
              v = s['valueVnd'] as int,
              c = b == q ? v : (v * b / q).round();
          s['qtyMilli'] = q - b;
          s['valueVnd'] = v - c;
          s['version'] = (s['version'] as int) + 1;
          cogs += c;
          itemRows.add({
            ...l,
            'cogsVnd': c,
            'productName': products[l['productId']]!['name'],
          });
        }
        if (discount > gross || paid > orderGross([gross - discount, surcharge]))
          throw StateError('Số tiền vượt tổng tiền bán.');
      } else {
        if (gross == 0) throw StateError('Tổng nhập phải lớn hơn 0.');
        final discounts=purchaseDiscountParts(lines.map((l)=>l['total'] as int).toList(),discount);
        var assigned = 0;
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i],
              s = stock[l['productId']]!,
              part = i == lines.length - 1
                  ? fee - assigned
                  : fee * (l['total'] as int) ~/ gross;
          assigned += part;
          s['qtyMilli'] = (s['qtyMilli'] as int) + (l['baseMilli'] as int);
          s['valueVnd'] = (s['valueVnd'] as int) + (l['total'] as int) + part - discounts[i];
          s['version'] = (s['version'] as int) + 1;
          itemRows.add({
            ...l,
            'allocatedFeeVnd': part,'allocatedDiscountVnd':discounts[i],
            'productName': products[l['productId']]!['name'],
          });
        }
        if (paid > gross + fee - discount) throw StateError('Số tiền trả vượt tổng nhập.');
      }
      final due = kind == 'sale' ? orderGross([gross - discount,surcharge]) - paid : gross + fee - discount - paid;
      for (final i in ids) tx.set(_doc('stock', i), stock[i]!);
      if(kind=='purchase') {
        for(final e in _purchasePriceUpdates(lines).entries) {
          tx.set(_doc('products',e.key),e.value,SetOptions(merge:true));
        }
      }
      final oldBalance = _int(bal.data()?['balanceVnd'] ?? 0, 'Công nợ');
      tx.set(
          bref,
          {
            'balanceVnd': oldBalance + due,
            'updatedAt': serverStamp
          },
          SetOptions(merge: true));
      final summary = {
        'grossVnd': gross,
        'cogsVnd': cogs,
        'paidVnd': paid,
        'receivableDelta': kind == 'sale' ? due : 0,
        'payableDelta': kind == 'purchase' ? due : 0
      };
      tx.set(dref, {
        'kind': kind,
        'counterpartyId': party,
        'counterpartyName': p.data()?['name'] ?? '',
        'lines': itemRows,
        'feeVnd': fee,
        'surchargeVnd': surcharge,
        'discountVnd': discount,
        'paidVnd': paid,
        'dueVnd': due,
        'returnedMilli': <String, int>{},
        'status': 'posted',
        'stockVersions': {for (final i in ids) i: stock[i]!['version']},
        'createdBy': uid,
        'createdAt': serverStamp,
        'summary': summary
      });
      return {'id': id, 'alreadyPosted': false, ...summary};
    });
  }

  static int _portion(int total, int part, int whole) =>
      whole == 0 ? 0 : (total * part + whole ~/ 2) ~/ whole;

  static Future<Map<String, dynamic>> returnSale(
      Map<String, dynamic> payload) async {
    final id = _text(payload['idempotencyKey'], 'Mã phiếu hoàn', max: 100);
    final originalId = _text(payload['originalId'], 'Mã phiếu bán', max: 150);
    final requested = (payload['lines'] as List? ?? const [])
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    if (requested.isEmpty || requested.length > 100) {
      throw StateError('Chọn ít nhất một dòng hàng cần hoàn.');
    }
    final returnedRef = _doc('documents', id);
    final originalRef = _doc('documents', originalId);
    return FamilyServer.runTransaction((tx) async {
      final prior = await tx.get(returnedRef);
      if (prior.exists) {
        return {'id': id, 'alreadyPosted': true, ...?prior.data()};
      }
      final originalSnap = await tx.get(originalRef);
      final original = originalSnap.data();
      if (!originalSnap.exists ||
          original?['kind'] != 'sale' ||
          original?['status'] != 'posted') {
        throw StateError('Chỉ hoàn được phiếu bán đã ghi sổ.');
      }
      final originalLines = (original?['lines'] as List? ?? const [])
          .map((raw) => Map<String, dynamic>.from(raw as Map))
          .toList();
      final oldReturned = Map<String, dynamic>.from(
          original?['returnedMilli'] as Map? ?? const {});
      final oldRestocked = Map<String, dynamic>.from(
          original?['restockedMilli'] as Map? ?? const {});
      final discount = _int(original?['discountVnd'] ?? 0, 'Chiết khấu');
      final gross = originalLines.fold<int>(
          0, (sum, line) => sum + _int(line['total'], 'Tổng dòng'));
      if (discount > gross)
        throw StateError('Chiết khấu phiếu gốc không hợp lệ.');

      final seen = <int>{};
      final itemReturns = <Map<String, dynamic>>[];
      final newReturned = Map<String, dynamic>.from(oldReturned);
      final newRestocked = Map<String, dynamic>.from(oldRestocked);
      final stockDeltas = <String, Map<String, int>>{};
      var refund = 0;
      var cogsReversed = 0;
      var discountAssigned = 0;
      final discountByLine = <int>[];
      for (var i = 0; i < originalLines.length; i++) {
        final lineGross = _int(originalLines[i]['total'], 'Tổng dòng');
        final part = i == originalLines.length - 1
            ? discount - discountAssigned
            : gross == 0
                ? 0
                : discount * lineGross ~/ gross;
        discountAssigned += part;
        discountByLine.add(part);
      }
      for (final request in requested) {
        final index = _int(request['index'], 'Dòng hàng');
        if (index >= originalLines.length || !seen.add(index)) {
          throw StateError('Dòng hàng hoàn không hợp lệ hoặc bị chọn lặp.');
        }
        final source = originalLines[index];
        final quantity =
            _int(request['quantityMilli'], 'Số lượng hoàn', min: 1);
        final originalQuantity =
            _int(source['quantityMilli'], 'Số lượng gốc', min: 1);
        final wasReturned = _int(oldReturned['$index'] ?? 0, 'Đã hoàn');
        final nowReturned = wasReturned + quantity;
        if (nowReturned > originalQuantity) {
          throw StateError(
              'Số lượng hoàn vượt lượng đã bán ở dòng ${index + 1}.');
        }
        final factor = _int(source['factorMilli'], 'Hệ số quy đổi', min: 1);
        final baseNumerator = quantity * factor;
        if (baseNumerator % 1000 != 0) {
          throw StateError(
              'Số lượng quy đổi của dòng ${index + 1} không chính xác.');
        }
        final netLine =
            _int(source['total'], 'Tổng dòng') - discountByLine[index];
        final returnValue = _portion(netLine, nowReturned, originalQuantity) -
            _portion(netLine, wasReturned, originalQuantity);
        refund += returnValue;
        newReturned['$index'] = nowReturned;
        final restock = request['restock'] == true;
        var restoredCogs = 0;
        if (restock) {
          final wasRestocked =
              _int(oldRestocked['$index'] ?? 0, 'Đã nhập lại kho');
          final nowRestocked = wasRestocked + quantity;
          if (nowRestocked > nowReturned) {
            throw StateError('Số lượng nhập lại kho vượt số đã hoàn.');
          }
          if (source['cogsVnd'] == null) {
            throw StateError(
                'Phiếu gốc không có giá vốn để nhập lại kho chính xác. Hãy bỏ chọn nhập lại kho hoặc đối soát thủ công.');
          }
          final lineCogs = _int(source['cogsVnd'], 'Giá vốn');
          restoredCogs = _portion(lineCogs, nowRestocked, originalQuantity) -
              _portion(lineCogs, wasRestocked, originalQuantity);
          newRestocked['$index'] = nowRestocked;
          final productId = _text(source['productId'], 'Mã hàng', max: 100);
          final delta = stockDeltas.putIfAbsent(
              productId, () => {'qtyMilli': 0, 'valueVnd': 0});
          delta['qtyMilli'] = delta['qtyMilli']! + baseNumerator ~/ 1000;
          delta['valueVnd'] = delta['valueVnd']! + restoredCogs;
        }
        cogsReversed += restoredCogs;
        itemReturns.add({
          'index': index,
          'productId': source['productId'],
          'productName': source['productName'] ?? source['productId'],
          'quantityMilli': quantity,
          'unit': source['unit'],
          'restock': restock,
          'baseMilli': baseNumerator ~/ 1000,
          'refundVnd': returnValue,
          'cogsReversedVnd': restoredCogs,
        });
      }
      if (refund <= 0) throw StateError('Giá trị hoàn phải lớn hơn 0.');
      final party = _text(original?['counterpartyId'], 'Khách hàng', max: 100);
      final balanceRef = _doc('balances', 'customer_$party');
      final stockRefs =
          stockDeltas.keys.map((key) => _doc('stock', key)).toList();
      final balanceSnap = await tx.get(balanceRef);
      final stockSnaps = await Future.wait(stockRefs.map(tx.get));
      final currentDue = _int(original?['dueVnd'] ?? 0, 'Công nợ phiếu');
      final dueReduction = refund < currentDue ? refund : currentDue;
      final cashRefund = refund - dueReduction;
      final currentBalance =
          _int(balanceSnap.data()?['balanceVnd'] ?? 0, 'Công nợ khách');
      if (currentBalance < dueReduction) {
        throw StateError(
            'Số công nợ tổng không khớp phiếu gốc; tải lại sổ rồi thử lại.');
      }
      for (var i = 0; i < stockSnaps.length; i++) {
        final delta = stockDeltas[stockRefs[i].id]!;
        final old = stockSnaps[i].data() ?? {};
        tx.set(stockRefs[i], {
          'holds':_holds(old),
          'qtyMilli':
              _int(old['qtyMilli'] ?? 0, 'Tồn kho') + delta['qtyMilli']!,
          'valueVnd':
              _int(old['valueVnd'] ?? 0, 'Giá trị tồn') + delta['valueVnd']!,
          'version': _int(old['version'] ?? 0, 'Phiên bản tồn') + 1,
          'updatedAt': serverStamp,
        });
      }
      tx.update(originalRef, {
        'returnedMilli': newReturned,
        'restockedMilli': newRestocked,
        'dueVnd': currentDue - dueReduction,
        'updatedAt': serverStamp,
      });
      if (dueReduction > 0) {
        tx.set(
            balanceRef,
            {
              'balanceVnd': currentBalance - dueReduction,
              'updatedAt': serverStamp,
            },
            SetOptions(merge: true));
      }
      tx.set(returnedRef, {
        'kind': 'saleReturn',
        'originalId': originalId,
        'reason': '${requested.first['reason'] ?? ''}'.trim(),
        'counterpartyId': party,
        'counterpartyName': original?['counterpartyName'] ?? '',
        'lines': itemReturns,
        'refundVnd': refund,
        'dueReductionVnd': dueReduction,
        'cashRefundVnd': cashRefund,
        'cogsReversedVnd': cogsReversed,
        'status': 'posted',
        'createdBy': uid,
        'createdAt': serverStamp,
      });
      tx.set(
          _doc('notifications', '${id}_created'),
          _notice('Đã ghi nhận hoàn hàng', 'Phiếu bán $originalId · $refund đ',
              'saleReturned', id));
      return {
        'id': id,
        'refundVnd': refund,
        'dueReductionVnd': dueReduction,
        'cashRefundVnd': cashRefund,
        'cogsReversedVnd': cogsReversed,
      };
    });
  }

  static Future<Map<String, dynamic>> returnPurchase(
      Map<String, dynamic> payload) async {
    final id = _text(payload['idempotencyKey'], 'Mã phiếu trả NCC', max: 100);
    final originalId = _text(payload['originalId'], 'Mã phiếu nhập', max: 150);
    final requested = (payload['lines'] as List? ?? const [])
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    if (requested.isEmpty || requested.length > 100) {
      throw StateError('Chọn ít nhất một dòng hàng cần trả nhà cung cấp.');
    }
    final returnedRef = _doc('documents', id);
    final originalRef = _doc('documents', originalId);
    return FamilyServer.runTransaction((tx) async {
      final prior = await tx.get(returnedRef);
      if (prior.exists)
        return {'id': id, 'alreadyPosted': true, ...?prior.data()};
      final originalSnap = await tx.get(originalRef);
      final original = originalSnap.data();
      if (!originalSnap.exists ||
          original?['kind'] != 'purchase' ||
          original?['status'] != 'posted') {
        throw StateError('Chỉ trả được phiếu nhập đã ghi sổ.');
      }
      final originalLines = (original?['lines'] as List? ?? const [])
          .map((raw) => Map<String, dynamic>.from(raw as Map))
          .toList();
      final oldReturned = Map<String, dynamic>.from(
          original?['returnedMilli'] as Map? ?? const {});
      final newReturned = Map<String, dynamic>.from(oldReturned);
      final seen = <int>{};
      final itemReturns = <Map<String, dynamic>>[];
      final stockDeltas = <String, int>{};
      var refund = 0;
      var totalBase = 0;
      for (final request in requested) {
        final index = _int(request['index'], 'Dòng hàng');
        if (index >= originalLines.length || !seen.add(index))
          throw StateError('Dòng trả hàng không hợp lệ hoặc bị chọn lặp.');
        final source = originalLines[index];
        final quantity = _int(request['quantityMilli'], 'Số lượng trả', min: 1);
        final originalQuantity =
            _int(source['quantityMilli'], 'Số lượng gốc', min: 1);
        final wasReturned = _int(oldReturned['$index'] ?? 0, 'Đã trả NCC');
        final nowReturned = wasReturned + quantity;
        if (nowReturned > originalQuantity)
          throw StateError(
              'Số lượng trả vượt lượng đã nhập ở dòng ${index + 1}.');
        final factor = _int(source['factorMilli'], 'Hệ số quy đổi', min: 1);
        final baseNumerator = quantity * factor;
        if (baseNumerator % 1000 != 0)
          throw StateError('Số lượng quy đổi không chính xác.');
        final originalCost = _int(source['total'], 'Tiền hàng') +
            _int(source['allocatedFeeVnd'] ?? 0, 'Phí phân bổ') - _int(source['allocatedDiscountVnd']??0,'Giảm giá phân bổ');
        final part = _portion(originalCost, nowReturned, originalQuantity) -
            _portion(originalCost, wasReturned, originalQuantity);
        refund += part;
        final base = baseNumerator ~/ 1000;
        totalBase += base;
        final productId = _text(source['productId'], 'Mã hàng', max: 100);
        stockDeltas[productId] = (stockDeltas[productId] ?? 0) + base;
        newReturned['$index'] = nowReturned;
        itemReturns.add({
          'index': index,
          'productId': productId,
          'productName': source['productName'] ?? productId,
          'quantityMilli': quantity,
          'unit': source['unit'],
          'baseMilli': base,
          'refundVnd': part
        });
      }
      if (refund <= 0) throw StateError('Giá trị trả phải lớn hơn 0.');
      final party =
          _text(original?['counterpartyId'], 'Nhà cung cấp', max: 100);
      final balanceRef = _doc('balances', 'supplier_$party');
      final stockRefs =
          stockDeltas.keys.map((key) => _doc('stock', key)).toList();
      final balanceSnap = await tx.get(balanceRef);
      final stockSnaps = await Future.wait(stockRefs.map(tx.get));
      final currentDue = _int(original?['dueVnd'] ?? 0, 'Công nợ phiếu');
      final dueReduction = refund < currentDue ? refund : currentDue;
      final cashRefund = refund - dueReduction;
      final currentBalance =
          _int(balanceSnap.data()?['balanceVnd'] ?? 0, 'Công nợ NCC');
      if (currentBalance < dueReduction)
        throw StateError(
            'Công nợ tổng không khớp phiếu gốc; tải lại rồi thử lại.');
      var inventoryValueRemoved = 0;
      for (var i = 0; i < stockSnaps.length; i++) {
        final ref = stockRefs[i], old = stockSnaps[i].data() ?? {};
        final qty = _int(old['qtyMilli'] ?? 0, 'Tồn kho');
        final value = _int(old['valueVnd'] ?? 0, 'Giá trị tồn');
        final returning = stockDeltas[ref.id]!;
        if (availableStock(old) < returning)
          throw StateError(
              'Tồn kho ${ref.id} không đủ để trả NCC; đã bán hoặc xuất bớt hàng.');
        final removedValue =
            returning == qty ? value : _portion(value, returning, qty);
        inventoryValueRemoved += removedValue;
        tx.set(ref, {
          'holds':_holds(old),
          'qtyMilli': qty - returning,
          'valueVnd': value - removedValue,
          'version': _int(old['version'] ?? 0, 'Phiên bản tồn') + 1,
          'updatedAt': serverStamp,
        });
      }
      tx.update(originalRef, {
        'returnedMilli': newReturned,
        'dueVnd': currentDue - dueReduction,
        'updatedAt': serverStamp
      });
      if (dueReduction > 0)
        tx.set(
            balanceRef,
            {
              'balanceVnd': currentBalance - dueReduction,
              'updatedAt': serverStamp
            },
            SetOptions(merge: true));
      final profitAdjustment = refund - inventoryValueRemoved;
      tx.set(returnedRef, {
        'kind': 'purchaseReturn',
        'originalId': originalId,
        'reason': '${requested.first['reason'] ?? ''}'.trim(),
        'counterpartyId': party,
        'counterpartyName': original?['counterpartyName'] ?? '',
        'lines': itemReturns,
        'refundVnd': refund,
        'dueReductionVnd': dueReduction,
        'cashRefundVnd': cashRefund,
        'inventoryValueRemovedVnd': inventoryValueRemoved,
        'profitAdjustmentVnd': profitAdjustment,
        'status': 'posted',
        'createdBy': uid,
        'createdAt': serverStamp,
      });
      tx.set(
          _doc('notifications', '${id}_created'),
          _notice('Đã ghi nhận trả hàng NCC',
              'Phiếu nhập $originalId · $refund đ', 'purchaseReturned', id));
      return {
        'id': id,
        'refundVnd': refund,
        'dueReductionVnd': dueReduction,
        'cashRefundVnd': cashRefund,
        'inventoryValueRemovedVnd': inventoryValueRemoved,
        'profitAdjustmentVnd': profitAdjustment,
        'quantityBaseMilli': totalBase
      };
    });
  }

  static dynamic _backupValue(dynamic value) {
    if(value is Timestamp)return value.toDate().toUtc().toIso8601String();
    if(value is Map)return value.map((k,v)=>MapEntry(k.toString(),_backupValue(v)));
    if(value is List)return value.map(_backupValue).toList();
    return value;
  }
  static Future<String> exportJson() async {
    final result = <String, dynamic>{
      'schemaVersion': 3,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'householdId': household
    };
    for (final name in [
      'products',
      'customers',
      'suppliers',
      'stock',
      'balances',
      'documents',
      'orders',
      'deliverySchedules',
      'notifications',
      'cashFunds',
      'cashJournal',
      'priceHistory',
      'growthTargets',
      'preorders',
      'customerGroups',
      'entries'
    ]) {
      final s =
          await collection(name).get(const GetOptions(source: Source.server));
      result[name] = s.docs
          .map((d) => {
                'id': d.id,
                ...Map<String,dynamic>.from(_backupValue(d.data()) as Map)
              })
          .toList();
    }
    return const JsonEncoder.withIndent('  ').convert(result);
  }
}

extension BookkeepingOperations on FamilyApi {
  static Future<Map<String, dynamic>> settle(Map<String, dynamic> payload) =>
      FamilyApi._postLedger({...payload, 'paidVnd': payload['amountVnd']});
  static Future<Map<String, dynamic>> returnSale(
          Map<String, dynamic> payload) =>
      FamilyApi.returnSale(payload);
  static Future<Map<String, dynamic>> returnPurchase(
          Map<String, dynamic> payload) =>
      FamilyApi.returnPurchase(payload);
}
