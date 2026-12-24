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

/// Positive decimal amount with at most three decimal places, in thousandths.
int parseOrderQuantity(String input, String label) {
  final value = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^[0-9]+(?:\.[0-9]{1,3})?$').hasMatch(value)) {
    throw StateError('$label: nhập số dương, tối đa 3 chữ số thập phân.');
  }
  final parts = value.split('.');
  final whole = int.tryParse(parts[0]);
  if (whole == null || whole > 9007199254740) {
    throw StateError('$label vượt giới hạn.');
  }
  final fraction = parts.length == 2 ? int.parse(parts[1].padRight(3, '0')) : 0;
  final milli = whole * 1000 + fraction;
  if (milli <= 0 || milli > 9007199254740991) {
    throw StateError('$label không hợp lệ.');
  }
  return milli;
}

int _safeOrderInt(BigInt value, String label) {
  if (value < BigInt.zero || value > BigInt.from(9007199254740991)) {
    throw StateError('$label vượt giới hạn.');
  }
  return value.toInt();
}

int orderBaseMilli(int quantity, int factor) {
  if (quantity <= 0 || factor <= 0) throw StateError('Số lượng/hệ số phải dương.');
  final numerator = BigInt.from(quantity) * BigInt.from(factor);
  final divisor = BigInt.from(1000);
  if (numerator % divisor != BigInt.zero) {
    throw StateError('Số lượng quy đổi không chính xác đến 3 chữ số thập phân.');
  }
  return _safeOrderInt(numerator ~/ divisor, 'Số lượng quy đổi');
}

int orderLineTotal(int quantity, int price) =>
    _safeOrderInt((BigInt.from(quantity) * BigInt.from(price) + BigInt.from(500)) ~/ BigInt.from(1000), 'Tiền hàng');

int orderGross(Iterable<int> totals) => _safeOrderInt(
    totals.fold(BigInt.zero, (sum, item) => sum + BigInt.from(item)), 'Tổng tiền hàng');


/// Distribute discount cumulatively to keep every row non-negative and total exact.
List<int> purchaseDiscountParts(List<int> totals,int discount) {
  final gross=orderGross(totals);
  if(gross<=0||discount<0||discount>gross)throw StateError('Giảm giá nhập không hợp lệ.');
  var running=0, previous=0;
  return totals.map((total){
    running+=total;
    final next=(BigInt.from(running)*BigInt.from(discount)~/BigInt.from(gross)).toInt();
    final part=next-previous;previous=next;return part;
  }).toList();
}
