import 'push_bridge.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, ValueNotifier;
import 'firebase_options.dart';
import 'v2_api.dart';
import 'server_transaction.dart';
import 'models.dart';
import 'family_names.dart';
import 'store.dart';

class CloudSync {
  CloudSync._();
  static final instance = CloudSync._();
  final sessionRevision = ValueNotifier<int>(0);
  bool ready = false;
  String? initializationError;
  String? sessionRestoreError;
  String? householdId;
  User? _authUser;
  StreamSubscription<User?>? _authSubscription;
  User? get currentUser => _authUser;
  Set<String> _memberIds = {};
  String? personAlias(dynamic identity) {
    final uid = identity?.toString() ?? '';
    return knownFamilyName([uid, if(uid == _authUser?.uid) _authUser?.email])
        ?? householdAlias(uid, _memberIds);
  }
  String personName(dynamic identity) => personAlias(identity) ??
      (identity == null || identity == '' ? '—' : identity == _authUser?.uid ? 'Bạn' : 'Thành viên khác');
  String get partnerName {
    final others = _memberIds.where((id) => id != _authUser?.uid).toList();
    if (others.length == 1) return personName(others.single);
    final me = personAlias(_authUser?.uid);
    return me == 'Tuấn' ? 'Uyên' : me == 'Uyên' ? 'Tuấn' : 'Người còn lại';
  }
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  final List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _cacheSubscriptions = [];
  Timer? _syncTimer;
  bool syncing = false;
  int _enqueuing = 0;
  Future<int>? _activeSync;
  String? lastSyncError;
  static const _writeTimeout = Duration(seconds: 45);

  void _watchAuth() {
    _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      if (_authUser?.uid != user?.uid) {
        householdId = null;
        _memberIds = {};
        _authUser = user;
        sessionRevision.value++;
      } else {
        _authUser = user;
      }
    });
  }

  Future<String?> initialize() async {
    try {
      // Initialize explicitly on every fresh page load. Firebase.initializeApp
      // returns the existing default app when already initialized by the host.
      if (kIsWeb) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
      } else {
        // Android keeps using its native Firebase configuration when one is added.
        await Firebase.initializeApp();
      }
      ready = true;
      initializationError = null;
      sessionRestoreError = null;
      try {
        final auth = FirebaseAuth.instance;
        _watchAuth();
        final user = await auth.authStateChanges().first;
        _authUser = user;
        if (user != null) {
          try {
            await _attachMember(user.uid);
          } catch (error) {
            if (_authUser?.uid == user.uid && error is FirebaseException &&
                ['unavailable', 'deadline-exceeded', 'network-request-failed'].contains(error.code)) {
              final cached = await Store.instance.householdFor(user.uid);
              if (_authUser?.uid == user.uid) {
                householdId = cached;
                if (cached != null) _startCacheListeners(cached);
              }
            } else {
              sessionRestoreError = '$error';
            }
          }
        }
      } catch (e) {
        // A stale browser session must not mark Firebase itself as unconfigured.
        sessionRestoreError = '$e';
      }
      _syncTimer ??= Timer.periodic(const Duration(seconds: 15), (_) => sync());
      return null;
    } catch (e) {
      ready = false;
      initializationError = '$e';
      return 'Chưa cấu hình Firebase: $e';
    } finally {
      sessionRevision.value++;
    }
  }

  Future<void> login(String email, String password) async {
    if (!ready) {
      final error = initializationError ?? 'Chưa khởi tạo Firebase.';
      if (error.contains('api-key-not-valid') ||
          error.contains('API key not valid')) {
        throw StateError(
            'Firebase từ chối API key. Kiểm tra Web API key trong Firebase Console → Project settings → General.');
      }
      throw StateError('Firebase chưa khởi tạo được: $error');
    }
    try {
      sessionRestoreError = null;
      _watchAuth();
      final credential = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password);
      final user = credential.user;
      if (user == null) {
        throw StateError('Firebase xác thực thành công nhưng không trả về tài khoản người dùng.');
      }
      if (_authUser?.uid != user.uid) {householdId = null; _memberIds = {};}
      _authUser = user;
      await _attachMember(user.uid);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'unauthorized-domain') {
        throw StateError(
            'Tên miền hiện tại chưa được cấp phép. Firebase Console → Authentication → Settings → Authorized domains, thêm ndtuan85-na.github.io.');
      }
      rethrow;
    } finally {
      sessionRevision.value++;
    }
  }

  Future<void> _attachMember(String uid) async {
    final member =
        await FirebaseFirestore.instance.collection('members').doc(uid).get();
    if (_authUser?.uid != uid) throw StateError('Phiên đăng nhập đã thay đổi.');
    final hid = member.data()?['householdId'];
    if (hid is! String || hid.isEmpty) {
      await FirebaseAuth.instance.signOut();
      _authUser = null;
      throw StateError('Tài khoản chưa được cấp quyền tham gia hộ gia đình.');
    }
    householdId = hid;
    try {
      final members = await FirebaseFirestore.instance.collection('members')
          .where('householdId', isEqualTo: hid).get().timeout(const Duration(seconds: 5));
      if (_authUser?.uid == uid && householdId == hid) {
        _memberIds = members.docs.map((d) => d.id).toSet();
      }
    } catch (_) { /* Alias lookup must not block login or offline reading. */ }
    if (_authUser?.uid != uid || householdId != hid) throw StateError('Phiên đăng nhập đã thay đổi.');
    await Store.instance.saveSyncContext(uid, hid);
    await _subscription?.cancel();
    _subscription = FirebaseFirestore.instance
        .collection('households')
        .doc(hid)
        .collection('entries')
        .snapshots()
        .listen((snapshot) async {
      for (final change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.removed) continue;
        final data = change.doc.data();
        if (data == null) continue;
        try {
          await Store.instance.acceptRemote(Entry(
              data['id'] as String,
              data['kind'] as String,
              data['created_at'] as String,
              Map<String, dynamic>.from(data['payload'] as Map)));
        } catch (_) {/* Dữ liệu lỗi được bỏ qua, không phá bản ghi khác. */}
      }
    });
    _startCacheListeners(hid);
    try {
      await FamilyServer.call('migrateReservations',{'householdId':hid,'actor':uid})
          .timeout(const Duration(seconds:15));
    } catch(e) {
      // Offline reading remains available. Every financial write separately
      // requires migration on the server before it can commit.
      if(_authUser?.uid==uid&&householdId==hid)sessionRestoreError='Kiểm tra tồn kê máy chủ: $e';
    }
    await sync();
  }

  void _startCacheListeners(String hid) {
    for (final subscription in _cacheSubscriptions) {
      subscription.cancel();
    }
    _cacheSubscriptions.clear();
    for (final name in [
      'products',
      'customers',
      'suppliers',
      'stock',
      'orders',
      'documents',
      'balances'
    ]) {
      final subscription = FirebaseFirestore.instance
          .collection('households')
          .doc(hid)
          .collection(name)
          .snapshots()
          .listen((snapshot) async {
        if (snapshot.metadata.isFromCache && snapshot.docs.isEmpty) return;
        final rows = snapshot.docs
            .map((doc) => {
                  'id': doc.id,
                  for (final field in doc.data().entries)
                    field.key: _cacheValue(field.value),
                })
            .toList();
        try {
          await Store.instance.replaceCachedMaster(hid, name, rows);
        } catch (e) {
          print("FamilyApp cache $name: $e");
        }
      }, onError: (_) {});
      _cacheSubscriptions.add(subscription);
    }
  }

  dynamic _cacheValue(dynamic value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is List) return value.map(_cacheValue).toList();
    if (value is Map) return value.map((key, item) => MapEntry(key.toString(), _cacheValue(item)));
    return value;
  }

  Future<bool> queueAndSync(String type, Map<String, dynamic> payload,
      {required String id}) async {
    final user = _authUser;
    final hid = householdId;
    if (user == null || hid == null) {
      throw StateError(
          'Đăng nhập trực tuyến vào hộ gia đình ít nhất một lần trước khi lưu phiếu offline.');
    }
    _enqueuing++;
    try {
      // Let any current drain finish before checking/inserting a new intent.
      await _activeSync;
      if (_authUser?.uid != user.uid || householdId != hid) {
        throw StateError('Phiên đăng nhập đã thay đổi.');
      }
      await Store.instance.enqueueOperation(
        id: id, uid: user.uid, householdId: hid, type: type, payload: payload,
      );
    } catch (error, stack) {
      print('FamilyApp enqueue [$id]: $error\n$stack');
      throw StateError('SQLite enqueue: $error');
    } finally {
      _enqueuing--;
    }
    try {
      await sync();
      return !await Store.instance.hasPendingOperation(id);
    } catch (error, stack) {
      print('FamilyApp sync [$id]: $error\n$stack');
      throw StateError('Sync / SQLite verification: $error');
    }
  }

  Future<bool> queueOrderAction(String type, String orderId, {int? expectedRevision, int deliveryPaidVnd = 0, String deliveryMethod = "cash", String deliveryFund = "self"}) async {
    if (!['confirmOrder', 'cancelOrder'].contains(type)) {
      throw ArgumentError('Thao tác phiếu không hợp lệ.');
    }
    final user = _authUser;
    final hid = householdId;
    if (user == null || hid == null) {
      throw StateError(
          'Đăng nhập trực tuyến vào hộ gia đình ít nhất một lần trước khi thao tác offline.');
    }
    final pending =
        await Store.instance.pendingOperations(uid: user.uid, householdId: hid);
    PendingOperation? prior;
    for (final op in pending) {
      if (['confirmOrder', 'cancelOrder'].contains(op.type) &&
          op.payload['orderId'] == orderId) {
        prior = op;
        break;
      }
    }
    if (prior != null) {
      if (prior.type != type)
        throw StateError(
            'Phiếu này đã có thao tác chờ đồng bộ: ${prior.type == 'confirmOrder' ? 'xác nhận' : 'hủy'}.');
      await sync();
      return !await Store.instance.hasPendingOperation(prior.id);
    }
    return queueAndSync(type, {'orderId': orderId, 'deliveryPaidVnd':deliveryPaidVnd, 'deliveryMethod':deliveryMethod, 'deliveryFund':deliveryFund, if(expectedRevision!=null)'expectedRevision':expectedRevision}, id: '${type}_$orderId');
  }

  /// Remove only a definitively stale local delivery/cancellation intent,
  /// after the server confirms that the order revision differs.
  Future<void> discardSaleRevisionConflict(String operationId) async {
    final user=_authUser,hid=householdId;
    if(user==null||hid==null)throw StateError('Hãy đăng nhập.');
    _enqueuing++;
    try{
      await _activeSync;
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      final pending=await Store.instance.pendingOperations(uid:user.uid,householdId:hid);
      final op=pending.firstWhere((p)=>p.id==operationId,orElse:()=>throw StateError('Thao tác không còn chờ đồng bộ.'));
      if(!['confirmOrder','cancelOrder'].contains(op.type)||!(op.lastError??'').contains('SALE_REVISION_CONFLICT:'))throw StateError('Không phải thao tác cũ bị từ chối.');
      final snap=await FirebaseFirestore.instance.collection('households').doc(hid).collection('orders').doc('${op.payload['orderId']}').get(const GetOptions(source:Source.server)).timeout(_writeTimeout);
      final order=snap.data();
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      if(order==null||order['kind']!='sale'||(order['revision']??0)==(op.payload['expectedRevision']??0))throw StateError('Chưa xác minh được phiên bản đơn đã thay đổi.');
      await Store.instance.completeOperation(op.id);
    }finally{_enqueuing--;}
    await sync();
  }

  Future<void> discardDeliveryPaymentConflict(String operationId) async {
    final user=_authUser,hid=householdId;
    if(user==null||hid==null)throw StateError('Hãy đăng nhập.');
    _enqueuing++;
    try{
      await _activeSync;
      final op=(await Store.instance.pendingOperations(uid:user.uid,householdId:hid)).firstWhere((p)=>p.id==operationId);
      if(op.type!='confirmOrder'||!(op.lastError??'').contains('DELIVERY_PAYMENT_CONFLICT:'))throw StateError('Không phải thao tác bị từ chối.');
      final snap=await FirebaseFirestore.instance.collection('households').doc(hid).collection('orders').doc('${op.payload['orderId']}').get(const GetOptions(source:Source.server)).timeout(_writeTimeout);
      if(_authUser?.uid!=user.uid||householdId!=hid||snap.data()?['status']!='confirmed')throw StateError('Chưa xác minh được trạng thái giao.');
      await Store.instance.completeOperation(op.id);
    }finally{_enqueuing--;}
    await sync();
  }

  /// A definite stock rejection is not a posted receipt. Never discard a
  /// timeout/unknown outcome or any existing sale document.
  Future<void> discardStockRejectedOperation(String operationId) async {
    final user=_authUser, hid=householdId;
    if(user==null||hid==null)throw StateError('Hãy đăng nhập.');
    _enqueuing++;
    try {
      await _activeSync;
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      final pending=await Store.instance.pendingOperations(uid:user.uid,householdId:hid);
      final op=pending.firstWhere((p)=>p.id==operationId,orElse:()=>throw StateError('Thao tác không còn chờ đồng bộ.'));
      final create=op.type=='createOrder'&&op.payload['kind']=='sale';
      final confirm=op.type=='confirmOrder';
      if((!create&&!confirm)||!(op.lastError??'').contains('SALE_STOCK_LIMIT:'))throw StateError('Không thể bỏ thao tác chưa rõ kết quả.');
      final orderId=create?'${op.payload['idempotencyKey']}':'${op.payload['orderId']}';
      final snap=await FirebaseFirestore.instance.collection('households').doc(hid).collection('orders').doc(orderId).get(const GetOptions(source:Source.server)).timeout(_writeTimeout);
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      if(create?snap.exists:(!snap.exists||snap.data()?['kind']!='sale'||snap.data()?['status']!='pending')) {
        throw StateError('Trạng thái máy chủ đã thay đổi. Hãy đồng bộ lại, không bỏ thao tác.');
      }
      await Store.instance.completeOperation(op.id);
    } finally {_enqueuing--;}
    await sync();
  }

  /// Do not discard real money transfers. This only removes a definitively
  /// rejected local request after explicit user confirmation and server check.
  Future<void> discardSettlementRejectedOperation(String operationId) async {
    final user=_authUser,hid=householdId;
    if(user==null||hid==null)throw StateError('Hãy đăng nhập.');
    _enqueuing++;
    try{
      await _activeSync;
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      final pending=await Store.instance.pendingOperations(uid:user.uid,householdId:hid);
      final op=pending.firstWhere((p)=>p.id==operationId,orElse:()=>throw StateError('Phiếu không còn chờ đồng bộ.'));
      if(op.type!='settlement'||!(op.lastError??'').contains('SETTLEMENT_LIMIT:'))throw StateError('Không thể bỏ phiếu chưa rõ kết quả.');
      final snap=await FirebaseFirestore.instance.collection('households').doc(hid).collection('documents').doc('${op.payload['idempotencyKey']}').get(const GetOptions(source:Source.server)).timeout(_writeTimeout);
      if(_authUser?.uid!=user.uid||householdId!=hid)throw StateError('Phiên đăng nhập đã thay đổi.');
      if(snap.exists)throw StateError('Phiếu đã tồn tại trên máy chủ. Không bỏ phiếu.');
      await Store.instance.completeOperation(op.id);
    }finally{_enqueuing--;}
    await sync();
  }

  Future<int> sync({bool retryRejectedSettlement=false}) async {
    if (_activeSync != null) return _activeSync!;
    if (_enqueuing > 0) return 0;
    final run = _drain(retryRejectedSettlement:retryRejectedSettlement);
    _activeSync = run;
    try {
      return await run;
    } finally {
      _activeSync = null;
    }
  }

  Future<int> _drain({required bool retryRejectedSettlement}) async {
    final user = _authUser;
    final hid = householdId;
    if (!ready || user == null || hid == null || syncing) return 0;
    syncing = true;
    var completed = 0;
    lastSyncError = null;
    try {
      // Drain the original SQLite outbox too. Those records predate the
      // financial-operation queue and must not be stranded on this device.
      final legacy = await Store.instance.pending();
      for (final entry in legacy) {
        if (_authUser?.uid != user.uid || householdId != hid) break;
        try {
          await FirebaseFirestore.instance
              .collection('households')
              .doc(hid)
              .collection('entries')
              .doc(entry.id)
              .set({
            'id': entry.id,
            'kind': entry.kind,
            'created_at': entry.createdAt,
            'payload': entry.data,
          }).timeout(_writeTimeout);
          await Store.instance.ack(entry.id);
          completed++;
        } catch (error) {
          lastSyncError = '$error';
          // Retain this entry and later operations until the connection or
          // permissions recover; setting the same document id is idempotent.
          return completed;
        }
      }
      final pending = await Store.instance
          .pendingOperations(uid: user.uid, householdId: hid);
      for (final operation in pending) {
        if (_authUser?.uid != user.uid || householdId != hid) break;
        if(operation.type=='settlement'&&(operation.lastError??'').contains('SETTLEMENT_LIMIT:')&&!retryRejectedSettlement){
          lastSyncError='Phiếu thu/trả cần đối soát thủ công: ${operation.lastError}';
          break;
        }
        try {
          final payload = operation.payload;
          switch (operation.type) {
            case 'createOrder':
              await FamilyApi.createOrder(payload).timeout(_writeTimeout);
              break;
            case 'confirmOrder':
              await FamilyApi.confirmOrder('${payload['orderId']}',deliveryPaidVnd:(payload['deliveryPaidVnd'] as num?)?.toInt()??0,deliveryMethod:'${payload['deliveryMethod']??'cash'}',deliveryFund:'${payload['deliveryFund']??'self'}',expectedRevision:(payload['expectedRevision'] as num?)?.toInt())
                  .timeout(_writeTimeout);
              break;
            case 'cancelOrder':
              await FamilyApi.cancelOrder('${payload['orderId']}',expectedRevision:(payload['expectedRevision'] as num?)?.toInt())
                  .timeout(_writeTimeout);
              break;
            case 'createExpense':
              await FamilyApi.createExpense(payload).timeout(_writeTimeout);
              break;
            case 'settlement':
              await FamilyApi.recordSettlement(payload).timeout(_writeTimeout);
              break;
            case 'saleReturn':
              await FamilyApi.returnSale(payload).timeout(_writeTimeout);
              break;
            case 'purchaseReturn':
              await FamilyApi.returnPurchase(payload).timeout(_writeTimeout);
              break;
            default:
              throw StateError(
                  'Loại dữ liệu chờ đồng bộ không được hỗ trợ: ${operation.type}');
          }
          await Store.instance.completeOperation(operation.id);
          completed++;
        } catch (error) {
          lastSyncError = '$error';
          await Store.instance.failOperation(operation.id, error);
          // Preserve the original order. Later receipts can depend on an earlier
          // master record/order, so do not skip a failed operation.
          break;
        }
      }
      return completed;
    } catch (error, stack) {
      lastSyncError = "SQLite / hàng đợi: $error";
      print("FamilyApp drain: $error\n$stack");
      return completed;
    } finally {
      syncing = false;
    }
  }

  Future<void> logout() async {
    try { await disableFamilyPush(); } catch (_) {}
    await _subscription?.cancel();
    for (final subscription in _cacheSubscriptions) {
      await subscription.cancel();
    }
    _cacheSubscriptions.clear();
    final uid = _authUser?.uid;
    if (uid != null) await Store.instance.clearSyncContext(uid);
    householdId = null;
    _memberIds = {};
    if (ready) await FirebaseAuth.instance.signOut();
    _authUser = null;
    await _authSubscription?.cancel();
    _authSubscription = null;
    sessionRevision.value++;
  }
}
