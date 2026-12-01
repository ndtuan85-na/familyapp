import 'dart:convert';

class Entry {
  final String id, kind, createdAt;
  final Map<String, dynamic> data;
  const Entry(this.id, this.kind, this.createdAt, this.data);
  Map<String, dynamic> toMap() => {'id': id, 'kind': kind, 'created_at': createdAt, 'data': jsonEncode(data)};
  factory Entry.fromMap(Map<String, dynamic> m) => Entry(m['id'] as String, m['kind'] as String, m['created_at'] as String, jsonDecode(m['data'] as String) as Map<String, dynamic>);
}

class PendingOperation {
  final String id;
  final String uid;
  final String householdId;
  final String type;
  final Map<String, dynamic> payload;
  final String createdAt;
  final int attempts;
  final String? lastError;

  const PendingOperation({
    required this.id,
    required this.uid,
    required this.householdId,
    required this.type,
    required this.payload,
    required this.createdAt,
    required this.attempts,
    this.lastError,
  });

  factory PendingOperation.fromMap(Map<String, dynamic> row) => PendingOperation(
        id: row['id'] as String,
        uid: row['uid'] as String,
        householdId: row['household_id'] as String,
        type: row['op_type'] as String,
        payload: Map<String, dynamic>.from(jsonDecode(row['payload'] as String) as Map),
        createdAt: row['created_at'] as String,
        attempts: (row['attempts'] as num?)?.toInt() ?? 0,
        lastError: row['last_error'] as String?,
      );
}

// Tiền và tổng tiền là số nguyên VND. Số lượng dùng đơn vị nhỏ nhất (x1000).
int money(Object? v) => (v as num?)?.toInt() ?? 0;
int quantity(Object? v) => (v as num?)?.toInt() ?? 0;
int lineTotal(int price, int quantityMilli) => (price * quantityMilli + 500) ~/ 1000;
int grossProfit(int revenue, int cogs) => revenue - cogs;
int netProfit(int revenue, int cogs, int expenses) => revenue - cogs - expenses;
