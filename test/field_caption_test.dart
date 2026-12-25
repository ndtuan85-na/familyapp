import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/field_caption.dart';

void main() {
  testWidgets('Caption stays above input at narrow width and large text', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child:
      SizedBox(width: 260, child: MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(1.5)), child:
        const FieldCaption(label: 'Ghi chú (không bắt buộc)', child: TextField(decoration: InputDecoration(border: OutlineInputBorder())))))))));
    final label = tester.getRect(find.text('Ghi chú (không bắt buộc)'));
    final field = tester.getRect(find.byType(TextField));
    expect(label.bottom, lessThan(field.top));
    await tester.enterText(find.byType(TextField), 'Nội dung');
    await tester.pump();
    expect(find.text('Ghi chú (không bắt buộc)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
