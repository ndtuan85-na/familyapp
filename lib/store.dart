import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'models.dart';

class Store {
  Store._();
  static final instance = Store._();
  Database? _db;
  Future<Database>? _opening;
  Future<Database> get db async {
    if (_db != null) return _db!;
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    try {
      final p = kIsWeb
          ? 'seafood_family_v1.db'
          : join(await getDatabasesPath(), 'seafood_family_v1.db');
      _db = await openDatabase(p, version: 2, onCreate: (db, _) async {
        await db.execute(
            'CREATE TABLE entries(id TEXT PRIMARY KEY, kind TEXT NOT NULL, created_at TEXT NOT NULL, data TEXT NOT NULL)');
        await db.execute(
            'CREATE INDEX idx_entries_kind_date ON entries(kind, created_at)');
        await db.execute(
            'CREATE TABLE outbox(id TEXT PRIMARY KEY, queued_at TEXT NOT NULL)');
        await _createSyncTables(db);
      }, onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createSyncTables(db);
      });
      return _db!;
    } finally {
      _opening = null;
    }
  }

  final changes = StreamController<void>.broadcast();

  Future<void> _createSyncTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS pending_operations(
      id TEXT PRIMARY KEY, uid TEXT NOT NULL, household_id TEXT NOT NULL,
      op_type TEXT NOT NULL, payload TEXT NOT NULL, created_at TEXT NOT NULL,
      attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT)''');
    await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_pending_owner ON pending_operations(uid, household_id, created_at)');
    await db.execute('''CREATE TABLE IF NOT EXISTS cached_master(
      household_id TEXT NOT NULL, collection_name TEXT NOT NULL,
      document_id TEXT NOT NULL, data TEXT NOT NULL,
      PRIMARY KEY(household_id, collection_name, document_id))''');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS sync_context(uid TEXT PRIMARY KEY, household_id TEXT NOT NULL)');
  }

  Future<void> saveSyncContext(String uid, String householdId) async {
    await (await db).insert(
        'sync_context', {'uid': uid, 'household_id': householdId},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> householdFor(String uid) async {
    final rows = await (await db).query('sync_context',
        columns: ['household_id'], where: 'uid=?', whereArgs: [uid], limit: 1);
    return rows.isEmpty ? null : rows.first['household_id'] as String?;
  }

  Future<void> clearSyncContext(String uid) async =>
      (await db).delete('sync_context', where: 'uid=?', whereArgs: [uid]);

  /// Save the financial operation locally before attempting any network write.
  Future<void> enqueueOperation({
    required String id,
    required String uid,
    required String householdId,
    required String type,
    required Map<String, dynamic> payload,
  }) async {
    final database = await db;
    // A single INSERT is atomic and avoids the web worker transaction wrapper.
    // IGNORE preserves the original payload on retries of the same operation.
    await database.insert('pending_operations', {
      'id': id,
      'uid': uid,
      'household_id': householdId,
      'op_type': type,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'attempts': 0,
      'last_error': null,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    final prior = await database.query('pending_operations',
        where: 'id=?', whereArgs: [id], limit: 1);
    if (prior.isEmpty || prior.first['uid'] != uid ||
        prior.first['household_id'] != householdId ||
        prior.first['op_type'] != type) {
      throw StateError('Không xác nhận được quyền sở hữu mã giao dịch.');
    }
    changes.add(null);
  }

  Future<List<PendingOperation>> pendingOperations(
      {String? uid, String? householdId}) async {
    final clauses = <String>[];
    final args = <Object?>[];
    if (uid != null) {
      clauses.add('uid=?');
      args.add(uid);
    }
    if (householdId != null) {
      clauses.add('household_id=?');
      args.add(householdId);
    }
    final rows = await (await db).query(
      'pending_operations',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: clauses.isEmpty ? null : args,
      orderBy: 'created_at ASC',
    );
    return rows.map(PendingOperation.fromMap).toList();
  }

  Future<bool> hasPendingOperation(String id) async =>
      (await (await db).query('pending_operations',
              columns: ['id'], where: 'id=?', whereArgs: [id], limit: 1))
          .isNotEmpty;

  Future<void> completeOperation(String id) async {
    await (await db)
        .delete('pending_operations', where: 'id=?', whereArgs: [id]);
    changes.add(null);
  }

  Future<void> failOperation(String id, Object error) async {
    await (await db).rawUpdate(
      'UPDATE pending_operations SET attempts=attempts+1, last_error=? WHERE id=?',
      ['$error', id],
    );
    changes.add(null);
  }

  Future<void> replaceCachedMaster(String householdId, String collectionName,
      List<Map<String, dynamic>> docs) async {
    final database = await db;
    await database.transaction<int>((txn) async {
      await txn.delete('cached_master',
          where: 'household_id=? AND collection_name=?',
          whereArgs: [householdId, collectionName]);
      final batch = txn.batch();
      for (final doc in docs) {
        final id = doc['id'];
        if (id is! String || id.isEmpty) continue;
        final data = Map<String, dynamic>.from(doc)..remove('id');
        batch.insert(
            'cached_master',
            {
              'household_id': householdId,
              'collection_name': collectionName,
              'document_id': id,
              'data': jsonEncode(data),
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit();
      return 1;
    });
    changes.add(null);
  }

  Future<List<Map<String, dynamic>>> cachedMaster(
      String householdId, String collectionName) async {
    final rows = await (await db).query('cached_master',
        where: 'household_id=? AND collection_name=?',
        whereArgs: [householdId, collectionName]);
    return rows
        .map((row) => {
              'id': row['document_id'],
              ...Map<String, dynamic>.from(
                  jsonDecode(row['data'] as String) as Map)
            })
        .toList();
  }

  Future<void> put(Entry e, {bool enqueue = true}) async {
    final d = await db;
    await d.transaction<int>((txn) async {
      await txn.insert('entries', e.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      if (enqueue)
        await txn.insert('outbox',
            {'id': e.id, 'queued_at': DateTime.now().toUtc().toIso8601String()},
            conflictAlgorithm: ConflictAlgorithm.replace);
      return 1;
    });
    changes.add(null);
  }

  Future<List<Entry>> all([String? kind]) async {
    final rows = await (await db).query('entries',
        where: kind == null ? null : 'kind = ?',
        whereArgs: kind == null ? null : [kind],
        orderBy: 'created_at DESC');
    return rows.map(Entry.fromMap).toList();
  }

  Future<List<Entry>> pending() async {
    final rows = await (await db).rawQuery(
        'SELECT e.* FROM entries e INNER JOIN outbox o ON e.id=o.id ORDER BY o.queued_at');
    return rows.map(Entry.fromMap).toList();
  }

  Future<void> ack(String id) async {
    await (await db).delete('outbox', where: 'id=?', whereArgs: [id]);
    changes.add(null);
  }

  Future<void> acceptRemote(Entry e) async {
    final d = await db;
    final local = await d.query('outbox', where: 'id=?', whereArgs: [e.id]);
    if (local.isNotEmpty) return; // không ghi đè thay đổi chưa gửi
    await put(e, enqueue: false);
  }
}
