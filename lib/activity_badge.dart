import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'cloud_sync.dart';
import 'v2_api.dart';

class ActivityBadge extends StatelessWidget {
  final Widget child;
  final String section;
  const ActivityBadge({super.key, required this.child, required this.section});
  @override
  Widget build(BuildContext context) {
    final uid = CloudSync.instance.currentUser?.uid;
    if (uid == null || CloudSync.instance.householdId == null) return child;
    return StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
      stream: FamilyApi.collection('notifications').snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.where((doc) {
          final r = doc.data();
          if (r['createdBy'] == uid || ((r['readBy'] as List?) ?? []).contains(uid)) return false;
          final title = '${r['title']}'.toLowerCase();
          final type = '${r['type']}';
          return switch(section) {
            'purchase' => title.contains('nhập') || title.contains('ncc'),
            'sale' => title.contains('bán') || title.contains('giao') || type == 'orderCancelled',
            'expense' => type == 'expenseRecorded',
            'stock' => type=='internalUseRecorded',
            'orders' => type.startsWith('order') || type.startsWith('delivery') || type.endsWith('Edited'),
            _ => false,
          };
        }).length ?? 0;
        return Badge(isLabelVisible: count > 0, label: Text(count > 99 ? '99+' : '$count'), child: child);
      });
  }
}
