import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

final _wholeAmount = RegExp(
  r'^(?:[0-9]+|[0-9]{1,3}(?:\.[0-9]{3})+|[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,3}(?: [0-9]{3})+)$',
);
String _groupDigits(String digits) =>
    digits.replaceFirst(RegExp(r'^0+(?=[0-9])'), '').replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Format whole VND for editing, without converting invalid or fractional
/// imported values into a different amount. Empty optional fields stay empty.
String moneyText(Object? value) {
  if (value == null) return '';
  final text = value is num && value.isFinite && value.abs() <= 9007199254740991 && value == value.truncate()
      ? value.toInt().toString()
      : value.toString().trim();
  if (!_wholeAmount.hasMatch(text)) return text;
  return _groupDigits(text.replaceAll(RegExp(r'[., ]'), ''));
}

/// Flutter input formatters only run on user edits. This controller also
/// formats initial values and programmatic assignments (e.g. "Thu đủ").
class MoneyController extends TextEditingController {
  MoneyController({Object? text}) : super(text: moneyText(text));

  @override
  String get text => super.text;

  @override
  set text(String value) {
    final formatted = moneyText(value);
    this.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  void setAmount(Object? amount) => text = moneyText(amount);
}

class MoneyInput extends TextInputFormatter {
  const MoneyInput();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    // Do not interfere with an active IME composition.
    if (!newValue.composing.isCollapsed) return newValue;
    var raw = newValue.text;
    if (!RegExp(r'^[0-9.]*$').hasMatch(raw) &&
        !_wholeAmount.hasMatch(raw)) return oldValue;

    var cursor = newValue.selection.extentOffset;
    if (cursor < 0 || cursor > raw.length) cursor = raw.length;

    // Backspace immediately after a separator should remove the preceding
    // digit as well, rather than getting stuck at a regenerated separator.
    final oldCursor = oldValue.selection.extentOffset;
    if (oldValue.selection.isCollapsed && newValue.selection.isCollapsed &&
        oldCursor > 1 && oldCursor <= oldValue.text.length &&
        cursor == oldCursor - 1 && oldValue.text[oldCursor - 1] == '.' &&
        raw == oldValue.text.replaceRange(oldCursor - 1, oldCursor, '')) {
      raw = raw.replaceRange(cursor - 1, cursor, '');
      cursor--;
    }

    final rightDigits = raw.substring(cursor).replaceAll(RegExp(r'[^0-9]'), '').length;
    final formatted = _groupDigits(raw.replaceAll(RegExp(r'[., ]'), ''));
    var offset = formatted.length;
    var remaining = rightDigits;
    while (offset > 0 && remaining > 0) {
      offset--;
      if (formatted[offset] != '.') remaining--;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
