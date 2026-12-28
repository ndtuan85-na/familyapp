import 'package:flutter/services.dart';
String moneyText(Object? value) {
  final digits='$value'.replaceAll(RegExp(r'[^0-9]'),'');
  return digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'),(_)=>'.');
}
class MoneyInput extends TextInputFormatter {
  const MoneyInput();
  @override TextEditingValue formatEditUpdate(TextEditingValue oldValue,TextEditingValue newValue) {
    if(!RegExp(r'^[0-9.]*$').hasMatch(newValue.text)) return oldValue;
    final text=moneyText(newValue.text);
    return TextEditingValue(text:text,selection:TextSelection.collapsed(offset:text.length));
  }
}
