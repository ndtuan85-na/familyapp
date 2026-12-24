// Only run on a temporary loopback HTTP origin, never with real Firebase data.
import 'dart:js_interop';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart';
import 'package:seafood_family_app/database_factory.dart';
import 'package:seafood_family_app/models.dart';
import 'package:seafood_family_app/store.dart';

@JS('familyappSmokeReport')
external void report(JSString message);

void check(bool ok, String label) {
  if (!ok) throw StateError(label);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  var stage = 'initialize';
  try {
    if (!['127.0.0.1', 'localhost'].contains(Uri.base.host)) {
      throw StateError('Smoke must run on loopback only');
    }
    initializeDatabaseFactoryForPlatform();
    final store = Store.instance;
    stage = 'open database';
    final dbs = await Future.wait([store.db, store.db]);
    check(identical(dbs[0], dbs[1]), 'Concurrent database open');
    stage = 'SQLite version query';
    debugPrint('SQLite engine: ${await dbs[0].rawQuery("SELECT sqlite_version() AS version")}');
    const id = 'test_order_001';
    const uid = 'test_user';
    const hid = 'test_household';
    if (Uri.base.queryParameters['phase'] == 'reopen') {
      stage = 'reopen persisted queue';
      final queue = await store.pendingOperations(uid: uid, householdId: hid);
      check(queue.length == 1 && queue.single.id == id && queue.single.attempts == 1, 'Queue persisted across reload');
      check(queue.single.payload['paidVnd'] == 400000, 'Original receipt kept');
      await store.completeOperation(id);
      check(!await store.hasPendingOperation(id), 'Ack removed confirmed item');
    } else {
      stage = 'write sync context';
      await store.saveSyncContext(uid, hid);
      check(await store.householdFor(uid) == hid, 'Context retained');
      stage = 'enqueue receipt';
      await store.enqueueOperation(id: id, uid: uid, householdId: hid, type: 'createOrder',
        payload: {'kind': 'purchase', 'paidVnd': 400000, 'lines': [{'productId': 'p1', 'quantityMilli': 5000, 'unitPrice': 80000}]});
      await store.enqueueOperation(id: id, uid: uid, householdId: hid, type: 'createOrder', payload: {'paidVnd': 1});
      check(await store.hasPendingOperation(id), 'Enqueue not lost');
      check((await store.pendingOperations(uid: uid, householdId: hid)).single.payload['paidVnd'] == 400000, 'Retry preserved payload');
      check((await store.pendingOperations(uid: 'other', householdId: hid)).isEmpty, 'Owner isolation');
      stage = 'retry and cached master';
      await store.failOperation(id, StateError('simulated network outage'));
      await store.replaceCachedMaster(hid, 'products', [{'id': 'p1', 'name': 'Test'}]);
      check((await store.cachedMaster(hid, 'products')).single['id'] == 'p1', 'Cache read/write');
      await store.put(const Entry('test_legacy', 'purchase', '2026-01-01T00:00:00Z', {'amount': 1}));
      check((await store.pending()).single.id == 'test_legacy', 'Legacy queue preserved');
      await store.ack('test_legacy');
      check((await store.pending()).isEmpty, 'Legacy ack');
    }
    report('PASS'.toJS);
  } catch (error, stack) {
    report('FAIL [$stage]: $error\n$stack'.toJS);
  }
}
