import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/preorder_product_editor.dart';
import '../lib/product_catalog_identity.dart';
import '../lib/quick_product_form.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets(
      'search as typed, reopen picker, save quantity and note at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final products = <String, Map<String, dynamic>>{
          'a': {'name': 'Cá thu', 'baseUnit': 'kg', 'category': 'Hải sản'},
          'b': {'name': 'Mực ống', 'baseUnit': 'kg', 'category': 'Hải sản'},
        };
        Map<String, dynamic>? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => TextButton(
                  onPressed: () async {
                    result = await Navigator.push<Map<String, dynamic>>(
                      ctx,
                      MaterialPageRoute(
                        builder: (_) => PreorderProductEditor(
                          products: products,
                          createProduct: (id, n, c, u) async =>
                              throw StateError('not expected'),
                        ),
                      ),
                    );
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();
        final search = find.byKey(const Key('preorder-product-search'));
        await tester.enterText(search, 'muc ong');
        await tester.pumpAndSettle();
        expect(find.text('Mực ống'), findsOneWidget);
        expect(find.text('Cá thu'), findsNothing);
        await tester.enterText(search, 'xyz');
        await tester.pumpAndSettle();
        expect(find.textContaining('Không tìm thấy hải sản'), findsOneWidget);
        expect(find.byKey(const Key('preorder-product-add')), findsOneWidget);
        await tester.enterText(search, 'cá thu');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cá thu'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('preorder-product-quantity')),
          '0,5',
        );
        await tester.enterText(
          find.byKey(const Key('preorder-product-note')),
          'Làm sạch',
        );
        await tester.tap(find.byKey(const Key('preorder-product-change')));
        await tester.pumpAndSettle();
        expect(search, findsOneWidget);
        await tester.enterText(search, 'muc ong');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mực ống'));
        await tester.pumpAndSettle();
        expect(find.text('0,5'), findsOneWidget);
        expect(find.text('Làm sạch'), findsOneWidget);
        await tester.ensureVisible(find.text('Lưu mặt hàng'));
        await tester.tap(find.text('Lưu mặt hàng'));
        await tester.pumpAndSettle();
        expect(result?['productId'], 'b');
        expect(result?['quantityMilli'], 500);
        expect(result?['note'], 'Làm sạch');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('quick create with search name, share catalog and auto-select', (
    tester,
  ) async {
    final products = <String, Map<String, dynamic>>{};
    int writes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PreorderProductEditor(
          products: products,
          createProduct: (id, n, c, u) async {
            writes++;
            expect(n, 'Cá cam');
            expect(u, 'kg');
            return QuickProductResult(id, {
              'name': n,
              'baseUnit': u,
              'category': c,
            }, created: true);
          },
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const Key('preorder-product-search')),
      'Cá cam',
    );
    await tester.tap(find.byKey(const Key('preorder-product-add')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(QuickProductDialog),
        matching: find.text('Cá cam'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Lưu và chọn'));
    await tester.pumpAndSettle();
    expect(writes, 1);
    expect(products.length, 1);
    expect(find.text('Cá cam'), findsOneWidget);
    expect(find.byKey(const Key('preorder-product-quantity')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
