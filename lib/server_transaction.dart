import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:collection/collection.dart';
import 'cloud_sync.dart';
import 'order_amount.dart';
import 'family_names.dart';

class ServerStamp { const ServerStamp(); }
const serverStamp = ServerStamp();
dynamic encodeServerValue(dynamic value) {
  if (value is Timestamp) return {'__familyTimestamp':[value.seconds,value.nanoseconds]};
  if (value is ServerStamp) return {'__familyNow':true};
  if (value is Map) return value.map((k,v)=>MapEntry(k.toString(),encodeServerValue(v)));
  if (value is Iterable) return value.map(encodeServerValue).toList();
  return value;
}
dynamic _native(dynamic value) {
  if (value is ServerStamp) return FieldValue.serverTimestamp();
  if (value is Map) return value.map((k,v)=>MapEntry(k.toString(),_native(v)));
  if (value is List) return value.map(_native).toList();
  return value;
}
int moneyInt(dynamic x) {
  if(x==null)return 0;
  if(x is! num||!x.isFinite||x!=x.round()||x.abs()>9007199254740991)throw StateError('Số liệu không hợp lệ.');
  return x.toInt();
}
Map<String,dynamic> _map(dynamic x)=>Map<String,dynamic>.from(x as Map? ?? {});
bool _pending(Map? x)=>x?['kind']=='sale'&&x?['status']=='pending';
int heldMilli(Map? s)=>_map(s?['holds']).values.fold<int>(0,(a,b){
  final x=moneyInt(b);if(x<=0)throw StateError('Lượng giữ hàng không hợp lệ.');return moneyInt(a+x);
});
/// Native Firestore transaction. Buffer all writes until every read finishes
/// (required by Firestore). Full top-level replacement for holds, not nested merge.
class FamilyTransaction {
  final String household;
  final Transaction native;
  FamilyTransaction(this.household,this.native);
  final reads=<String,Future<DocumentSnapshot<Map<String,dynamic>>>>{};
  final writes=<String,Map<String,dynamic>?>{};
  final refs=<String,DocumentReference<Map<String,dynamic>>>{};
  final modes=<String,String>{};
  String key(DocumentReference<Map<String,dynamic>> ref){
    final prefix='households/$household/';
    if(!ref.path.startsWith(prefix))throw StateError('Sai hộ gia đình.');
    final k=ref.path.substring(prefix.length);refs[k]=ref;return k;
  }
  Future<DocumentSnapshot<Map<String,dynamic>>> get(DocumentReference<Map<String,dynamic>> ref)=>reads.putIfAbsent(key(ref),()=>native.get(ref));
  void set(DocumentReference<Map<String,dynamic>> ref,Map<String,dynamic> data,[SetOptions? options]){
    final k=key(ref);
    if(options==null){writes[k]=data;modes[k]='set';}
    else {writes[k]={...?writes[k],...data};modes.putIfAbsent(k,()=> 'merge');}
  }
  void update(DocumentReference<Map<String,dynamic>> ref,Map<String,dynamic> data)=>set(ref,data,SetOptions(merge:true));
  void delete(DocumentReference<Map<String,dynamic>> ref){final k=key(ref);writes[k]=null;modes[k]='delete';}
  Future<Map<String,dynamic>?> before(String k)async=>(await get(refs[k]!)).data();
  Future<Map<String,dynamic>?> after(String k)async{
    final b=await before(k);final w=writes[k];
    return w==null?null:modes[k]=='set'?{...w}:{...?b,...w};
  }
}

class FamilyServer {
  static FirebaseFirestore get db=>FirebaseFirestore.instance;
  static const fresh=GetOptions(source:Source.server);
  static String get hid=>CloudSync.instance.householdId??(throw StateError('Hãy đăng nhập.'));
  static String get actor=>CloudSync.instance.currentUser?.uid??(throw StateError('Hãy đăng nhập.'));
  static DocumentReference<Map<String,dynamic>> root(String h)=>db.collection('households').doc(h);
  static void session(String h,String a){if(hid!=h||actor!=a)throw StateError('Phiên đã đổi.');}
  static Future<T> runTransaction<T>(Future<T> Function(FamilyTransaction) action)async{
    final h=hid,a=actor;
    await _migrate(h,a);
    final r=root(h), marker=r.collection('system').doc('sparkRevision');
    Object? callbackError; StackTrace? callbackStack;
    try { return await db.runTransaction<T>((native)async{
      callbackError=null; callbackStack=null;
      try {
      session(h,a);
      final revision=await native.get(marker);
      if(!revision.exists)throw StateError('Chưa chuẩn bị tồn kê.');
      final tx=FamilyTransaction(h,native);
      final result=await action(tx);
      if(tx.writes.isEmpty)return result;
      await _derive(tx,r,a);
      final finalRows=<String,Map<String,dynamic>?>{};
      for(final k in tx.writes.keys) {
        final row=await tx.after(k);
        if(k.startsWith('stock/')&&row!=null) {
          row['qtyMilli']=moneyInt(row['qtyMilli']);row['valueVnd']=moneyInt(row['valueVnd']);row['version']=moneyInt(row['version']);
          row['holds']=_map(row['holds']);row['reservedMilli']=heldMilli(row);
          final b=await tx.before(k);
          final shortfall=row['reservedMilli']-row['qtyMilli'];
          final oldShort=heldMilli(b)-moneyInt(b?['qtyMilli']);
          if(row['qtyMilli']<0||row['valueVnd']<0||shortfall>(oldShort>0?oldShort:0))throw StateError('Không đủ tồn kê.');
        }
        finalRows[k]=row;
      }
      if(finalRows.length>=490)throw StateError('Phiếu quá lớn; hãy chia phiếu.');
      session(h,a);
      for(final e in finalRows.entries){
        if(e.value==null)native.delete(tx.refs[e.key]!);
        else native.set(tx.refs[e.key]!,Map<String,dynamic>.from(_native(e.value) as Map));
      }
      native.update(marker,{'version':moneyInt(revision.data()?['version'])+1,'actor':a,'at':FieldValue.serverTimestamp()});
      return result;
      } catch(e,stack) { callbackError=e; callbackStack=stack; rethrow; }
    }); } catch(e) {
      // FlutterFire Web may convert Dart callback exceptions to generic JS errors.
      // Preserve the original business error for queue recovery/stock warnings.
      if(callbackError!=null)Error.throwWithStackTrace(callbackError!,callbackStack!);
      rethrow;
    }
  }
  static Future<Map<String,dynamic>> _migrate(String h,String a)async{
    final r=root(h), ref=r.collection('system').doc('sparkRevision');
    // One inexpensive server read on normal operations, transaction repeats it.
    if((await ref.get(fresh)).exists)return {'alreadyMigrated':true};
    try { return await db.runTransaction((tx)async{
      session(h,a);final mark=await tx.get(ref);
      if(mark.exists)return {'alreadyMigrated':true};
      final orders=await r.collection('orders').get(fresh), stocks=await r.collection('stock').get(fresh);
      final before=<String,Map<String,dynamic>>{},holds=<String,Map<String,dynamic>>{},updates=<String,Map<String,dynamic>>{};
      for(final d in orders.docs){
        final o=(await tx.get(d.reference)).data();if(o==null)continue;
        if(o['status']=='processing')throw StateError('Có đơn cũ đang xử lý; cần đối chiếu chứng từ: ${d.id}');
        if(!_pending(o))continue;
        final lines=<Map<String,dynamic>>[];
        for(final l in o['lines'] as List){
          final row=_map(l), pid=row['productId'] as String;
          final n=orderBaseMilli(moneyInt(row['quantityMilli']),moneyInt(row['factorMilli']));
          row['baseMilli']=n;lines.add(row);
          final m=holds.putIfAbsent(pid,()=>{});m[d.id]=moneyInt(m[d.id])+n;
        }
        if(o['reservationVersion']!=1||!const DeepCollectionEquality().equals(lines,o['lines']))updates[d.id]={'reservationVersion':1,'lines':lines};
      }
      for(final d in stocks.docs){final s=(await tx.get(d.reference)).data();if(s!=null)before[d.id]=s;}
      final next=<String,Map<String,dynamic>>{},conflicts=<Map<String,dynamic>>[];
      for(final p in {...before.keys,...holds.keys}){
        final old=before[p]??{},value={'qtyMilli':0,'valueVnd':0,'version':0,...old,'holds':holds[p]??<String,dynamic>{}};
        value['reservedMilli']=heldMilli(value);
        if(moneyInt(value['reservedMilli'])>moneyInt(value['qtyMilli']))conflicts.add({'productId':p,'missingMilli':moneyInt(value['reservedMilli'])-moneyInt(value['qtyMilli'])});
        if(!const DeepCollectionEquality().equals(old,value))next[p]=value;
      }
      if(updates.length+next.length>=450)throw StateError('Dữ liệu cũ quá lớn; cần hỗ trợ chuyển đổi theo lô.');
      session(h,a);
      for(final e in updates.entries)tx.update(r.collection('orders').doc(e.key),e.value);
      for(final e in next.entries)tx.set(r.collection('stock').doc(e.key),e.value);
      tx.set(ref,{'version':1,'actor':a,'at':FieldValue.serverTimestamp(),'conflicts':conflicts});
      return {'ok':true,'conflicts':conflicts};
    }); } on FirebaseException catch(e) {
      // A second phone can finish migration while this attempt is in flight.
      if((e.code=='permission-denied'||e.code=='aborted')&&(await ref.get(fresh)).exists)return {'alreadyMigrated':true};
      rethrow;
    }
  }
  static Future<List<QueryDocumentSnapshot<Map<String,dynamic>>>> _members(String h)async=>
      (await db.collection('members').where('householdId',isEqualTo:h).get(fresh)).docs;
  static Future<void> _derive(FamilyTransaction tx,DocumentReference<Map<String,dynamic>> r,String a)async{
    final changes=<String,({Map<String,dynamic>? before,Map<String,dynamic>? after})>{};
    for(final k in tx.writes.keys.toList())changes[k]=(before:await tx.before(k),after:await tx.after(k));
    final movements=<({String key,String kind,int delta,String method,String fund})>[];
    void emit(String k,String kind,int n,[String method='',String fund='self']){if(n!=0)movements.add((key:k,kind:kind,delta:n,method:method,fund:fund));}
    final priceFields=['retailVnd','wholesaleVnd','wholesaleConfigured','lastPurchaseVnd','retailThresholdMilli','retailThresholdVnd'];
    final source=changes.keys.where((k)=>k.startsWith('documents/')&&changes[k]!.after?['kind']=='purchaseEditAudit').firstOrNull??
      changes.keys.where((k)=>k.startsWith('documents/')&&changes[k]!.after?['kind']=='purchase').firstOrNull??'master';
    for(final e in changes.entries){
      final k=e.key,b=e.value.before,v=e.value.after;if(v==null)continue;
      if(k.startsWith('products/')){
        final old=<String,dynamic>{},next=<String,dynamic>{};
        for(final f in priceFields){if(b?[f]!=v[f]){old[f]=b?[f];next[f]=v[f];}}
        if(next.isNotEmpty)tx.set(r.collection('priceHistory').doc(),{'productId':k.split('/')[1],'productName':v['name']??'','before':old,'after':next,'source':source,'actor':a,'at':serverStamp});
      }
      if(k.startsWith('orders/')&&v['kind']=='sale'){
        final was=_pending(b)?moneyInt(b?['paidVnd']):0;
        if(_pending(v))emit(k,'saleAdvance',moneyInt(v['paidVnd'])-was);
        else if(v['status']=='cancelled'&&_pending(b))emit(k,'saleAdvanceRefund',-was);
      }
      if(!k.startsWith('documents/')||v['status']!='posted')continue;
      final kind=v['kind'];
      if(kind=='purchase')emit(k,b==null?'purchasePayment':'purchasePaymentCorrection',-(moneyInt(v['paidVnd'])-(b?['status']=='posted'?moneyInt(b?['paidVnd']):0)));
      if(b!=null)continue;
      if(kind=='sale'){
        final prior=changes['orders/${v['relatedId']}']?.before;
        final advance=_pending(prior)?moneyInt(prior?['paidVnd']):0;
        final receipt=moneyInt(v['paidVnd'])-advance;
        if(receipt<0)throw StateError('Tiền thu giao không hợp lệ.');
        emit(k,'salePayment',receipt,'${v['deliveryPaymentMethod']??'cash'}','${v['deliveryFund']??'self'}');
      }
      if(kind=='collect')emit(k,'collect',moneyInt(v['paidVnd']),'${v['paymentMethod']??''}');
      if(kind=='paySupplier')emit(k,'paySupplier',-moneyInt(v['paidVnd']),'${v['paymentMethod']??''}');
      if(kind=='expense')emit(k,'expense',-moneyInt(v['amountVnd']));
      if(kind=='saleReturn')emit(k,'saleReturn',-moneyInt(v['cashRefundVnd']));
      if(kind=='purchaseReturn')emit(k,'purchaseReturn',moneyInt(v['cashRefundVnd']));
    }
    if(movements.isEmpty)return;
    final other=movements.any((m)=>m.fund=='other')?(await _members(r.id)).where((d)=>d.id!=a).map((d)=>d.id).toList():<String>[];
    final delta=<String,int>{};
    for(final m in movements){
      if(m.fund!='self'&&(m.fund!='other'||other.length!=1))throw StateError('Không xác định được quỹ nhận.');
      final owner=m.fund=='self'?a:other.single, id='person_$owner';
      delta[owner]=moneyInt((delta[owner]??0)+m.delta);
      tx.set(r.collection('cashJournal').doc(),{'kind':m.kind,'from':m.delta<0?id:'','to':m.delta>0?id:'','amount':m.delta.abs(),'delta':m.delta,'source':m.key,'sourceId':m.key.split('/')[1],'method':m.method,'actor':a,'owner':owner,'note':m.kind,'at':serverStamp});
    }
    for(final e in delta.entries){
      final f=r.collection('cashFunds').doc('person_${e.key}'),old=(await tx.get(f)).data()??{};
      tx.set(f,{'owner':e.key,'name':fundName(f.id,{'owner':e.key,...old},email:e.key==a?CloudSync.instance.currentUser?.email:null,alias:CloudSync.instance.personAlias(e.key)),'balance':moneyInt(moneyInt(old['balance'])+e.value),'updatedAt':serverStamp},SetOptions(merge:true));
    }
  }
  static Future<Map<String,dynamic>> call(String name,Map<String,dynamic> data)async{
    final h=hid,a=actor,r=root(h);
    if((data['householdId']??h)!=h||(data['actor']??a)!=a)throw StateError('Sai phiên đăng nhập.');
    if(name=='migrateReservations')return _migrate(h,a);
    if(name=='initCashFunds'){
      return runTransaction((tx)async{
        final members=await _members(h);
        for(final m in members){
          final f=r.collection('cashFunds').doc('person_${m.id}'),old=(await tx.get(f)).data();
          final email=m.id==a?CloudSync.instance.currentUser?.email:m.data()['email']?.toString();
          final alias=householdAlias(m.id,members.map((d)=>d.id));
          final label=fundName(f.id,{'owner':m.id,'name':old?['name']??m.data()['name']},email:email,alias:alias);
          if(old==null)tx.set(f,{'owner':m.id,'name':label,'balance':0,'updatedAt':serverStamp});
          else if(old['name']!=label)tx.update(f,{'name':label});
        }
        return {'ok':true};
      });
    }
    if(name=='cashOperation'){
      final id=data['id'] as String,kind=data['kind'],n=moneyInt(data['amount']),note='${data['note']??''}'.trim();
      final from=kind=='in'?'':'${data['from']}',to=kind=='out'?'':'${data['to']}';
      if(!RegExp(r'^[A-Za-z0-9_-]{1,150}$').hasMatch(id)||!['in','out','transfer'].contains(kind)||n<=0||note.isEmpty||note.length>300||from==to)throw StateError('Giao dịch quỹ không hợp lệ.');
      return runTransaction((tx)async{
        final journal=r.collection('cashJournal').doc('manual_$id'),old=(await tx.get(journal)).data();
        if(old!=null){
          if(old['actor']!=a||old['kind']!=kind||old['from']!=from||old['to']!=to||old['amount']!=n||old['note']!=note)throw StateError('Mã giao dịch đã dùng với nội dung khác.');
          return {'ok':true,'alreadyPosted':true};
        }
        for(final k in [from,to].where((x)=>x.isNotEmpty)){
          final f=r.collection('cashFunds').doc(k),v=(await tx.get(f)).data();
          if(v==null)throw StateError('Quỹ không tồn tại.');
          if(k==from&&v['owner']!=a)throw StateError('Chỉ chi/chuyển từ quỹ của mình.');
          final balance=moneyInt(v['balance']);
          if(k==from&&kind=='transfer'&&balance<n)throw StateError('Quỹ không đủ tiền.');
          tx.update(f,{'balance':moneyInt(balance+(k==to?n:-n)),'updatedAt':serverStamp});
        }
        tx.set(journal,{'kind':kind,'from':from,'to':to,'amount':n,'note':note,'actor':a,'at':serverStamp});
        tx.set(r.collection('notifications').doc('cash_$id'),{'type':'cashMovement','title':kind=='transfer'?'Đã chuyển quỹ':'Đã điều chỉnh quỹ','body':note,'orderId':id,'readBy':[],'createdBy':a,'createdAt':serverStamp});
        return {'ok':true};
      });
    }
    if(name=='deleteFamilyMaster'){
      final kind=data['kind'] as String,id=data['id'] as String;
      if(!['products','customers','suppliers'].contains(kind))throw StateError('Danh mục không hợp lệ.');
      return runTransaction((tx)async{
        // Queries follow the revision read: all business writers change it.
        for(final c in ['orders','documents','entries','deliverySchedules','preorders']){
          final docs=await r.collection(c).get(fresh);
          for(final d in docs.docs){
            final v=d.data();
            if(kind=='products'?(v['productId']==id||(v['lines'] as List? ?? []).any((l)=>l is Map&&l['productId']==id)):(v['counterpartyId']==id||(v['customerIds'] as List? ?? []).contains(id)))throw StateError('Danh mục đã được sử dụng.');
          }
        }
        final ref=r.collection(kind=='products'?'stock':'balances').doc(kind=='products'?id:'${kind=='customers'?'customer':'supplier'}_$id');
        final s=(await tx.get(ref)).data();
        if(moneyInt(s?['qtyMilli'])!=0||moneyInt(s?['balanceVnd'])!=0||heldMilli(s)!=0)throw StateError('Còn tồn hoặc công nợ.');
        tx.delete(r.collection(kind).doc(id));if(s!=null)tx.delete(ref);
        return {'ok':true};
      });
    }
    if(name=='seedCatalog'){
      final rows=jsonDecode(await rootBundle.loadString('assets/catalog.json')) as List;
      return runTransaction((tx)async{
        final docs=await r.collection('products').get(fresh),ids=docs.docs.map((d)=>d.id).toSet(),names=docs.docs.map((d)=>'${d.data()['name']}'.trim().toLowerCase()).toSet();
        var added=0,skipped=0;
        for(final raw in rows){
          final row=_map(raw),id='${row['code']}',n='${row['name']}';
          if(ids.contains(id)||names.contains(n.trim().toLowerCase())){skipped++;continue;}
          tx.set(r.collection('products').doc(id),{'name':n,'category':row['category'],'baseUnit':row['base_unit'],'sourceType':row['source_type'],'units':<String,dynamic>{},'retailVnd':0,'wholesaleVnd':0,'createdAt':serverStamp,'createdBy':a});
          ids.add(id);names.add(n.trim().toLowerCase());added++;
        }
        return {'added':added,'skipped':skipped};
      });
    }
    throw StateError('Thao tác không hỗ trợ.');
  }
}
