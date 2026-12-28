import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'cloud_sync.dart';

/// All business writes are submitted for validation and commit by Firebase.
/// Reads are fresh, never from the offline cache; the server compares them
/// inside its own Firestore transaction before accepting any mutation.
class ServerStamp {
  const ServerStamp();
}
const serverStamp = ServerStamp();

dynamic encodeServerValue(dynamic value) {
  if (value is Timestamp) {
    return {'__familyTimestamp': [value.seconds, value.nanoseconds]};
  }
  if (value is ServerStamp) return {'__familyNow': true};
  if (value is Map) {
    return value.map((key, val) => MapEntry(key.toString(), encodeServerValue(val)));
  }
  if (value is Iterable) return value.map(encodeServerValue).toList();
  return value;
}

class FamilyTransaction {
  final String household;
  FamilyTransaction(this.household);
  final reads = <String, Future<DocumentSnapshot<Map<String, dynamic>>>>{};
  final writes = <Map<String, dynamic>>[];
  String key(DocumentReference<Map<String, dynamic>> ref) {
    final prefix = 'households/$household/';
    if (!ref.path.startsWith(prefix)) throw StateError('Sai hộ gia đình.');
    return ref.path.substring(prefix.length);
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> get(
      DocumentReference<Map<String, dynamic>> ref) =>
      reads.putIfAbsent(key(ref), () => ref.get(const GetOptions(source: Source.server)));

  void set(DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data, [SetOptions? options]) {
    writes.add({'path': key(ref), 'mode': options == null ? 'set' : 'merge',
      'data': encodeServerValue(data)});
  }

  void update(DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data) {
    writes.add({'path': key(ref), 'mode': 'update', 'data': encodeServerValue(data)});
  }

  void delete(DocumentReference<Map<String, dynamic>> ref) {
    writes.add({'path': key(ref), 'mode': 'delete'});
  }
}

class FamilyServer {
  static FirebaseFunctions get functions => FirebaseFunctions.instance;
  static Future<Map<String, dynamic>> call(String name, Map<String, dynamic> data) async {
    final result = await functions.httpsCallable(name,
      options: HttpsCallableOptions(timeout: const Duration(seconds: 90))).call(data);
    return Map<String, dynamic>.from(result.data as Map);
  }

  static Future<T> runTransaction<T>(Future<T> Function(FamilyTransaction) action) async {
    final hid = CloudSync.instance.householdId;
    final actor = CloudSync.instance.currentUser?.uid;
    if (hid == null || actor == null) throw StateError('Hãy đăng nhập.');
    await call('migrateReservations', {'householdId':hid,'actor':actor});
    for (var attempt = 0; attempt < 5; attempt++) {
      final tx = FamilyTransaction(hid);
      final result = await action(tx);
      if (CloudSync.instance.currentUser?.uid != actor ||
          CloudSync.instance.householdId != hid) throw StateError('Phiên đã đổi.');
      if (tx.writes.isEmpty) return result;
      final reads = <String, dynamic>{};
      for (final entry in tx.reads.entries) {
        reads[entry.key] = encodeServerValue((await entry.value).data());
      }
      try {
        await call('commitFamilyOperation', {'householdId':hid,'actor':actor,
          'reads': reads, 'writes': tx.writes});
        return result;
      } on FirebaseFunctionsException catch (e) {
        if (e.code != 'aborted' || attempt == 4) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 100 * (attempt + 1)));
      }
    }
    throw StateError('Dữ liệu đã thay đổi. Hãy thử lại.');
  }
}
