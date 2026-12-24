import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:seafood_family_app/main.dart';

void main() {
  for (final width in [320.0, 390.0, 1024.0]) {
    testWidgets('Home navigation at width $width without Firebase', (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const SeafoodApp());
      await tester.pumpAndSettle();
      expect(find.text('Nhập hàng'), findsOneWidget);
      expect(find.text('Bán hàng'), findsOneWidget);
      expect(tester.getCenter(find.text('Nhập hàng')).dx, lessThan(tester.getCenter(find.text('Bán hàng')).dx));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Phiếu'));
      await tester.pumpAndSettle();
      expect(find.text('Phiếu nhập'), findsOneWidget);
      expect(tester.getCenter(find.text('Nhập hàng')).dx, lessThan(tester.getCenter(find.text('Bán hàng')).dx));
      expect(tester.getCenter(find.text('Phiếu nhập')).dy, lessThan(tester.getCenter(find.text('Đơn bán & giao hàng')).dy));
      await tester.tap(find.text('Kho'));
      await tester.pumpAndSettle();
      expect(find.text('Kho hàng'), findsOneWidget);
      await tester.tap(find.text('Thêm'));
      await tester.pumpAndSettle();
      expect(find.text('Quản lý & cài đặt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
