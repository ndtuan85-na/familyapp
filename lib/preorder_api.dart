import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'server_transaction.dart';
import 'v2_api.dart';
import 'preorder_logic.dart';
import 'order_amount.dart';

class PreorderApi {
  static String newId() => const Uuid().v4();
  static Future<void> save(
    String id,
    int revision,
    Map<String, dynamic> data,
  ) async {
    final lines = preorderLines(data);
    if (lines.isEmpty ||
        lines.length > 100 ||
        lines.any(
          (l) =>
              preorderInt(l['quantityMilli']) <= 0 ||
              '${l['note'] ?? ''}'.length > 300,
        ))
      throw StateError('Kiểm tra số lượng, ghi chú và mặt hàng.');
    final name = '${data['counterpartyName'] ?? ''}'.trim();
    if ('${data['note'] ?? ''}'.length > 500 ||
        '${data['phone'] ?? ''}'.length > 240 ||
        customerGroup(data).length > 60)
      throw StateError('Thông tin đặt trước quá dài.');
    if (name.isEmpty || name.length > 120)
      throw StateError('Nhập tên khách hàng.');
    final h = FamilyApi.household,
        a = FamilyApi.uid,
        r = FamilyServer.root(h),
        ref = r.collection('preorders').doc(id);
    await FamilyServer.runTransaction((tx) async {
      final old = (await tx.get(ref)).data();
      if (old != null &&
          (old['status'] != 'open' || preorderInt(old['revision']) != revision))
        throw StateError('Đơn đặt trước đã thay đổi. Mở lại để cập nhật.');
      if (old == null && revision != 0) throw StateError('Không tìm thấy đơn.');
      final partyId = '${data['counterpartyId'] ?? ''}';
      if ((old?['convertedIds'] as List? ?? []).isNotEmpty &&
          partyId != old?['counterpartyId'])
        throw StateError('Không đổi khách của đơn đã chốt một phần.');
      final party = partyId.isEmpty
          ? null
          : (await tx.get(r.collection('customers').doc(partyId))).data();
      if (partyId.isNotEmpty && party == null)
        throw StateError('Khách hàng không còn tồn tại.');
      final cooked = <Map<String, dynamic>>[];
      for (final l in lines) {
        final p = (await tx.get(
          r.collection('products').doc(l['productId'] as String),
        )).data();
        if (p == null || p['baseUnit'] != l['unit'])
          throw StateError('Danh mục hàng hoặc đơn vị đã thay đổi.');
        cooked.add({...l, 'productName': p['name']});
      }
      final resolvedGroup = party == null ? customerGroup(data) :
          (data['groupBefore']==null?activeCustomerGroup(party,old??data):resolveCustomerGroup(party,data['groupBefore'] as String?,data['group'] as String?));
      if(party!=null && data['groupBefore']!=null && (resolvedGroup!=customerGroup(party)||!party.containsKey('group'))) {
        tx.update(r.collection('customers').doc(partyId),{'group':resolvedGroup,'updatedAt':serverStamp});
      }
      tx.set(ref, {
        'counterpartyId':partyId, 'phone':party?['phone']??data['phone']??'', 'note':data['note']??'',
        'counterpartyName': party?['name'] ?? name,
        'group': resolvedGroup,
        'lines': cooked,
        'status': 'open',
        'revision': revision + 1,
        'createdAt': old?['createdAt'] ?? serverStamp,
        'createdBy': old?['createdBy'] ?? a,
        'updatedAt': serverStamp,
        'updatedBy': a,
        'convertedIds': old?['convertedIds'] ?? [],
        if (old?['lastConvertedLines'] != null)
          'lastConvertedLines': old!['lastConvertedLines'],
      });
    });
  }

  static Future<void> cancel(String id, int revision) async {
    final ref = FamilyApi.collection('preorders').doc(id);
    await FamilyServer.runTransaction((tx) async {
      final old = (await tx.get(ref)).data();
      if (old == null ||
          old['status'] != 'open' ||
          preorderInt(old['revision']) != revision)
        throw StateError('Đơn đã thay đổi. Mở lại.');
      tx.update(ref, {
        'status': 'cancelled',
        'revision': revision + 1,
        'updatedAt': serverStamp,
        'updatedBy': FamilyApi.uid,
      });
    });
  }

  /// Each conversion is one transaction: source, sale and stock holds all commit together.
  /// Revision-specific order ID makes repeated requests safe, including network retry.
  static Future<String> convert(
    String id,
    int revision,
    List<int> quantities,
    bool wholesale,
    List<Map<String, dynamic>> expected,
  ) async {
    final h = FamilyApi.household, a = FamilyApi.uid, r = FamilyServer.root(h);
    final ref = r.collection('preorders').doc(id),
        saleId = 'pre_${id}_$revision',
        saleRef = r.collection('orders').doc(saleId);
    return FamilyServer.runTransaction((tx) async {
      final existing = (await tx.get(saleRef)).data();
      if (existing != null) {
        if (existing['preorderId'] != id ||
            existing['preorderRevision'] != revision)
          throw StateError('Mã đơn đã được sử dụng.');
        final actual = preorderLines(existing);
        if (actual.length != expected.length ||
            List.generate(
              actual.length,
              (i) =>
                  actual[i]['productId'] != expected[i]['productId'] ||
                  actual[i]['quantityMilli'] != expected[i]['quantityMilli'] ||
                  actual[i]['unitPrice'] != expected[i]['unitPrice'] ||
                  actual[i]['note'] != expected[i]['note'],
            ).any((v) => v))
          throw StateError(
            'Đơn đã được chốt với số lượng hoặc giá khác. Mở lại danh sách.',
          );
        return saleId;
      }
      final old = (await tx.get(ref)).data();
      if (old == null ||
          old['status'] != 'open' ||
          preorderInt(old['revision']) != revision)
        throw StateError('Đơn đặt trước đã thay đổi. Mở lại.');
      final original = preorderLines(old);
      if (quantities.length != original.length)
        throw StateError('Danh sách đã thay đổi.');
      final selected = <Map<String, dynamic>>[],
          remaining = <Map<String, dynamic>>[];
      for (var i = 0; i < original.length; i++) {
        final l = original[i],
            q = quantities[i],
            max = preorderInt(l['quantityMilli']);
        if (q < 0 || q > max) throw StateError('Số lượng chuyển không hợp lệ.');
        if (q > 0) selected.add({...l, 'quantityMilli': q});
        if (q < max) remaining.add({...l, 'quantityMilli': max - q});
      }
      if (selected.isEmpty) throw StateError('Chọn ít nhất một mặt hàng.');
      final products = <String, Map<String, dynamic>>{},
          stocks = <String, Map<String, dynamic>>{};
      for (final pid in preorderDemand(selected).keys) {
        products[pid] =
            (await tx.get(r.collection('products').doc(pid))).data() ??
            (throw StateError('Mặt hàng đã bị xóa.'));
        stocks[pid] =
            (await tx.get(r.collection('stock').doc(pid))).data() ?? {};
      }
      final name = '${old['counterpartyName']}';
      final issues = preorderShortages(name, selected, stocks);
      if (issues.isNotEmpty) throw StateError(issues.join('\n'));
      final priced = pricedPreorderLines(selected, products, wholesale);
      if (priced.length != expected.length ||
          List.generate(
            priced.length,
            (i) =>
                priced[i]['productId'] != expected[i]['productId'] ||
                priced[i]['quantityMilli'] != expected[i]['quantityMilli'] ||
                priced[i]['unitPrice'] != expected[i]['unitPrice'],
          ).any((v) => v))
        throw StateError(
          '$name: giá hàng đã thay đổi. Xem lại trước khi chốt.',
        );
      final oldParty = '${old['counterpartyId'] ?? ''}',
          partyId = oldParty.isEmpty ? 'pre_customer_$id' : oldParty,
          partyRef = r.collection('customers').doc(partyId);
      final party = (await tx.get(partyRef)).data();
      if (oldParty.isNotEmpty && party == null)
        throw StateError('$name: khách hàng đã bị xóa.');
      if (party == null)
        tx.set(partyRef, {
          'name': name,
          'phone': old['phone'] ?? '',
          'group': customerGroup(old),
          'createdAt': serverStamp,
          'createdBy': a,
        });
      for (final e in preorderDemand(selected).entries) {
        final s = stocks[e.key]!,
            holds = Map<String, dynamic>.from(s['holds'] as Map? ?? {});
        holds[saleId] = e.value;
        tx.update(r.collection('stock').doc(e.key), {'holds': holds});
      }
      tx.set(saleRef, {
        'kind': 'sale',
        'counterpartyId': partyId,
        'counterpartyName': party?['name'] ?? name,
        'counterpartyPhone': party?['phone'] ?? old['phone'] ?? '',
        'counterpartyAddress': party?['address'] ?? '',
        'counterpartyGroup': activeCustomerGroup(party,old),
        'deliveryNote': old['note'] ?? '',
        'lines': priced,
        'grossVnd': orderGross(priced.map((l) => preorderInt(l['total']))),
        'paidVnd': 0,
        'feeVnd': 0,
        'discountVnd': 0,
        'surchargeVnd': 0,
        'scheduledAt': Timestamp.fromDate(
          DateTime.now().add(const Duration(hours: 1)),
        ),
        'status': 'pending',
        'reservationVersion': 1,
        'reminderSent': false,
        'overdueSent': false,
        'createdBy': a,
        'createdAt': serverStamp,
        'preorderId': id,
        'preorderRevision': revision,
      });
      tx.update(ref, {
        'counterpartyId': partyId,
        'lines': remaining,
        'status': remaining.isEmpty ? 'converted' : 'open',
        'revision': revision + 1,
        'convertedIds': [...(old['convertedIds'] as List? ?? []), saleId],
        'lastConvertedLines': priced,
        'updatedAt': serverStamp,
        'updatedBy': a,
      });
      tx.set(r.collection('notifications').doc('pre_$saleId'), {
        'type': 'orderCreated',
        'title': 'Đơn bán từ đặt trước',
        'body': name,
        'orderId': saleId,
        'readBy': [],
        'createdBy': a,
        'createdAt': serverStamp,
      });
      return saleId;
    });
  }
}
