import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'customer_search.dart';
import 'field_caption.dart';
import 'order_amount.dart';
import 'pending_order_summary.dart';
import 'preorder_logic.dart';
import 'product_catalog_identity.dart';
import 'quick_product_form.dart';

typedef PreorderProductCatalog = Map<String, Map<String, dynamic>>;

/// A full-screen picker avoids a keyboard covering the old dropdown.
/// Catalog selection is explicit; creating a catalog item never posts stock.
class PreorderProductEditor extends StatefulWidget {
  const PreorderProductEditor({
    super.key,
    required this.products,
    required this.createProduct,
    this.initial,
  });
  final PreorderProductCatalog products;
  final Future<QuickProductResult> Function(
    String id,
    String name,
    String category,
    String unit,
  )
  createProduct;
  final Map<String, dynamic>? initial;
  @override
  State<PreorderProductEditor> createState() => _PreorderProductEditorState();
}

class _PreorderProductEditorState extends State<PreorderProductEditor> {
  late String id = '${widget.initial?['productId'] ?? ''}';
  late bool choosing = !widget.products.containsKey(id);
  final search = TextEditingController();
  late final qty = TextEditingController(
    text: pendingQuantity(
      preorderInt(widget.initial?['quantityMilli'] ?? 1000),
    ),
  );
  late final note = TextEditingController(
    text: '${widget.initial?['note'] ?? ''}',
  );
  bool adding = false;
  String? error;
  @override
  void dispose() {
    search.dispose();
    qty.dispose();
    note.dispose();
    super.dispose();
  }

  void selectProduct(String key) {
    FocusScope.of(context).unfocus();
    setState(() {
      id = key;
      choosing = false;
      error = null;
    });
  }

  void openPicker() {
    FocusScope.of(context).unfocus();
    setState(() {
      search.clear();
      choosing = true;
      error = null;
    });
  }

  Future<void> addProduct() async {
    if (adding) return;
    FocusScope.of(context).unfocus();
    final initialName = search.text.trim();
    // Use the same UUID for all attempts within this quick-create dialog.
    final newId = const Uuid().v4();
    setState(() => adding = true);
    try {
      final result = await showDialog<QuickProductResult>(
        context: context,
        barrierDismissible: false,
        builder: (_) => QuickProductDialog(
          initialName: initialName,
          preorder: true,
          save: (n, c, u) => widget.createProduct(newId, n, c, u),
        ),
      );
      if (!mounted || result == null) return;
      // Parent draft shares this catalog copy, including on subsequent lines.
      widget.products[result.id] = result.data;
      selectProduct(result.id);
    } finally {
      if (mounted) setState(() => adding = false);
    }
  }

  void saveLine() {
    try {
      final p = widget.products[id];
      if (p == null) throw StateError('Chọn mặt hàng.');
      final q = parseOrderQuantity(qty.text, 'Số lượng');
      if (q <= 0) throw StateError('Số lượng phải lớn hơn 0.');
      Navigator.pop(context, {
        'productId': id,
        'productName': p['name'],
        'unit': p['baseUnit'],
        'quantityMilli': q,
        'note': note.text.trim(),
      });
    } catch (e) {
      setState(() => error = e is StateError ? '${e.message}' : '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = CustomerSearch.ordered(
      widget.products.entries,
      search.text,
      name: (e) => '${e.value['name'] ?? ''}',
      extra: (e) =>
          '${e.key} ${e.value['category'] ?? ''} ${e.value['baseUnit'] ?? ''}',
    );
    final product = widget.products[id];
    return PopScope(
      canPop: !adding,
      child: Scaffold(
        appBar: AppBar(
          title: Text(choosing ? 'Chọn hải sản' : 'Hải sản đặt trước'),
        ),
        body: SafeArea(
          child: choosing
              ? CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const Key('preorder-product-search'),
                              controller: search,
                              enabled: !adding,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: 'Tìm hải sản có/không dấu',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: search.text.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Xóa tìm kiếm',
                                        onPressed: () {
                                          search.clear();
                                          setState(() {});
                                        },
                                        icon: const Icon(Icons.clear),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton.tonalIcon(
                              key: const Key('preorder-product-add'),
                              onPressed: adding ? null : addProduct,
                              icon: const Icon(Icons.add),
                              label: const Text('Thêm hải sản mới'),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${matches.length} mặt hàng · Chọn để nhập số lượng',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (matches.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Không tìm thấy hải sản. Sửa từ khóa hoặc bấm Thêm hải sản mới.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((ctx, i) {
                          final e = matches[i], p = e.value;
                          return Card(
                            child: ListTile(
                              title: Text('${p['name'] ?? e.key}'),
                              subtitle: Text(
                                '${p['baseUnit'] ?? ''} · ${p['category'] ?? 'Hải sản'}',
                              ),
                              trailing: Icon(
                                e.key == id
                                    ? Icons.check_circle_outline
                                    : Icons.chevron_right,
                              ),
                              onTap: adding ? null : () => selectProduct(e.key),
                            ),
                          );
                        }, childCount: matches.length),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FieldCaption(
                      label: 'Mặt hàng',
                      child: OutlinedButton.icon(
                        key: const Key('preorder-product-change'),
                        onPressed: openPicker,
                        icon: const Icon(Icons.search),
                        label: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${product?['name'] ?? 'Chọn mặt hàng'}',
                              ),
                            ),
                            const Icon(Icons.keyboard_arrow_down),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: openPicker,
                        icon: const Icon(Icons.add),
                        label: const Text('Chọn hoặc thêm hải sản khác'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FieldCaption(
                      label: 'Số lượng (${product?['baseUnit'] ?? ''})',
                      child: TextField(
                        key: const Key('preorder-product-quantity'),
                        controller: qty,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(errorText: error),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FieldCaption(
                      label: 'Ghi chú riêng',
                      child: TextField(
                        key: const Key('preorder-product-note'),
                        controller: note,
                        maxLength: 300,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          hintText: 'Ví dụ: làm sạch, cắt khúc',
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: saveLine,
                      child: const Text('Lưu mặt hàng'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
