// No production configuration. Only the demo project and loopback emulators.
import 'dart:js_interop';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:seafood_family_app/cloud_sync.dart';
import 'package:seafood_family_app/database_factory.dart';
import 'package:seafood_family_app/store.dart';
import 'package:seafood_family_app/v2_api.dart';

@JS('familyappSmokeReport')
external void report(JSString message);
void check(bool ok, String label) { if (!ok) throw StateError(label); }

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  try {
    if (Uri.base.host != '127.0.0.1') throw StateError('Local emulator only');
    initializeDatabaseFactoryForPlatform();
    await Firebase.initializeApp(options: const FirebaseOptions(
      apiKey: 'fake-api-key', appId: '1:123456789:web:0123456789abcdef',
      messagingSenderId: '123456789', projectId: 'demo-familyapp'));
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
    final sync = CloudSync.instance;
    sync.ready = true;
    await sync.login('smoke@example.test', 'test-only-password');
    final stock = FamilyApi.collection('stock').doc('p1');
    final balance = FamilyApi.collection('balances');
    final orders = FamilyApi.collection('orders');
    final docs = FamilyApi.collection('documents');
    final purchase = <String, dynamic>{
      'idempotencyKey':'purchase_smoke_001', 'kind':'purchase',
      'counterpartyId':'s1','scheduledAt':'2026-01-01T10:00:00Z',
      'paidVnd':400000,'feeVnd':0,'discountVnd':0,
      'lines':[{'productId':'p1','unit':'kg','quantityMilli':5000,
        'factorMilli':1000, 'unitPrice':80000,'salePriceVnd':100000}],
    };
    check(await sync.queueAndSync('createOrder', purchase, id:'purchase_smoke_001'), 'Purchase queue sync: ${sync.lastSyncError}');
    check((await orders.doc('purchase_smoke_001').get()).data()?['status']=='pending', 'Purchase pending');
    check(!(await stock.get()).exists, 'Pending must not change stock');
    await FamilyApi.createOrder(purchase);
    check(await sync.queueOrderAction('confirmOrder','purchase_smoke_001'), 'Confirm purchase: ${sync.lastSyncError}');
    await FamilyApi.confirmOrder('purchase_smoke_001');
    check((await stock.get()).data()?['qtyMilli']==5000, 'Purchase quantity once');
    check((await stock.get()).data()?['valueVnd']==400000, 'Purchase value once');
    check((await balance.doc('supplier_s1').get()).data()?['balanceVnd']==0, 'Supplier debt');
    final firstUid = sync.currentUser!.uid;
    await sync.logout();
    await sync.login('partner@example.test', 'test-only-password');
    final secondUid = sync.currentUser!.uid;
    check(firstUid != secondUid && sync.householdId == 'smoke_household', 'Distinct accounts share the same household');
    check((await stock.get(const GetOptions(source: Source.server))).data()?['qtyMilli']==5000, 'Partner sees first member purchase');
    check((await orders.doc('purchase_smoke_001').get()).data()?['createdBy']==firstUid, 'Purchase ownership retained');
    final sale = <String,dynamic>{
      'idempotencyKey':'sale_smoke_001','kind':'sale','counterpartyId':'c1',
      'scheduledAt':'2026-01-01T11:00:00Z','paidVnd':100000,'deliveryNote':'Test-only delivery',
      'lines':[{'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':100000},
               {'productId':'p1','unit':'kg','quantityMilli':1000,'factorMilli':1000,'unitPrice':100000}],
    };
    check(await sync.queueAndSync('createOrder',sale,id:'sale_smoke_001'), 'Sale queue sync: ${sync.lastSyncError}');
    final pendingSale = (await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()!;
    check(pendingSale['status']=='pending' && pendingSale['counterpartyPhone']=='0000000000' && pendingSale['deliveryNote']=='Test-only delivery', 'Pending sale contact snapshot and note');
    check((await stock.get()).data()?['qtyMilli']==5000, 'Pending sale must not change stock');
    check(!(await docs.doc('sale_smoke_001_posted').get()).exists, 'Save alone does not create a posted sale');
    final beforeDeliveryBalance = await balance.doc('customer_c1').get();
    check(!beforeDeliveryBalance.exists || beforeDeliveryBalance.data()?['balanceVnd']==0, 'Save alone does not add customer debt');
    await sync.logout();
    await sync.login('smoke@example.test', 'test-only-password');
    check((await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()?['status']=='pending', 'First account sees partner pending sale');
    check(await sync.queueOrderAction('confirmOrder','sale_smoke_001'), 'Confirm sale: ${sync.lastSyncError}');
    await FamilyApi.confirmOrder('sale_smoke_001');
    check((await stock.get()).data()?['qtyMilli']==3000, 'Sale quantity once');
    check((await stock.get()).data()?['valueVnd']==240000, 'Sale remaining inventory value');
    check((await balance.doc('customer_c1').get()).data()?['balanceVnd']==100000, 'Customer debt');
    check((await docs.doc('sale_smoke_001_posted').get()).data()?['summary']['cogsVnd']==160000, 'COGS');
    check((await Store.instance.pendingOperations(uid:sync.currentUser!.uid,householdId:sync.householdId)).isEmpty,'Queue empty after ack');
    check((await orders.doc('sale_smoke_001').get()).data()?['createdBy']==secondUid, 'Sale attributed to partner');
    await sync.logout();
    await sync.login('partner@example.test', 'test-only-password');
    final delivered = (await orders.doc('sale_smoke_001').get(const GetOptions(source: Source.server))).data()!;
    check(delivered['status']=='confirmed' && delivered['confirmedBy']==firstUid && delivered['deliveryConfirmed']==true, 'Partner sees delivered status and confirmer');
    await FamilyApi.confirmOrder('sale_smoke_001');
    check((await stock.get(const GetOptions(source: Source.server))).data()?['qtyMilli']==3000, 'Both members can see sale, duplicate confirm cannot double deduct');
    check((await balance.doc('customer_c1').get(const GetOptions(source: Source.server))).data()?['balanceVnd']==100000, 'Duplicate confirm cannot double debt');
    var denied = false;
    try {
      await FirebaseFirestore.instance.collection('households').doc('other_household').collection('stock').doc('p1').get(const GetOptions(source: Source.server));
    } on FirebaseException catch (e) { denied = e.code == 'permission-denied'; }
    check(denied, 'Unrelated household access denied');
    report('PASS'.toJS);
  } catch (error, stack) { report('FAIL: $error\n$stack'.toJS); }
}
