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
      expect(find.text('Bảng giá'),findsOneWidget);
      await tester.tap(find.text('Bảng giá'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập để xem bảng giá.'),findsOneWidget);
      await tester.tap(find.text('Công nợ'));
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập tài khoản gia đình để xem công nợ.'),findsOneWidget);
      expect(find.byType(NavigationBar),findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,3);
      await tester.tap(find.text('Thêm'));
      await tester.pumpAndSettle();
      expect(find.text('Quản lý & cài đặt'), findsOneWidget);
      expect(find.text('Khách hàng & nhà cung cấp'),findsOneWidget);
      expect(find.text('Công nợ'),findsOneWidget); // only the bottom navigation
      expect(find.text('Bảng giá'),findsOneWidget);
      await tester.tap(find.text('Cài đặt'));
      await tester.pumpAndSettle();
      expect(find.text('Sao lưu dữ liệu'),findsOneWidget);
      expect(find.text('Phiếu chờ đồng bộ'),findsOneWidget);
      expect(find.text('Sổ thiết bị cũ'),findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
