/// Parse optional whole-VND amounts without silently accepting invalid text.
int parseOrderAmount(String input, String label) {
  final value = input.trim();
  if (value.isEmpty) return 0;
  if (!RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:\.[0-9]{3})+|[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,3}(?: [0-9]{3})+)$').hasMatch(value)) {
    throw StateError('$label: nhập số tiền nguyên VND không âm.');
  }
  final amount = int.tryParse(value.replaceAll(RegExp(r'[., ]'), ''));
  if (amount == null || amount > 9007199254740991) {
    throw StateError('$label: số tiền vượt giới hạn.');
  }
  return amount;
}
