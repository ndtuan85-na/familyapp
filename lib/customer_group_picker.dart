import 'package:flutter/material.dart';
import 'customer_groups.dart';
import 'customer_group_catalog.dart';

Future<String?> pickCustomerGroup(
  BuildContext context, {
  required String current,
  required Iterable<String> options,
  required String customerName,
  bool updatesCustomer = true,
}) async {
  String chosen = current;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: Text('Nhóm của $customerName'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (updatesCustomer)
                const Text(
                  'Nhóm được lưu vào danh mục khách; các đơn chưa giao tự cập nhật theo nhóm mới.',
                ),
              const SizedBox(height: 12),
              CustomerGroupOptions(
                existing: [...options, current, chosen],
                builder: (ctx, groups, failed) => Column(
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final g in groups)
                          ChoiceChip(
                            label: Text(g),
                            selected: chosen == g,
                            onSelected: (_) => refresh(() => chosen = g),
                          ),
                      ],
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final n = await showAddCustomerGroup(ctx, groups);
                        if (n != null && ctx.mounted) refresh(() => chosen = n);
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm nhóm mới'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, normalizeCustomerGroup(chosen)),
            child: const Text('Lưu nhóm'),
          ),
        ],
      ),
    ),
  );
}
