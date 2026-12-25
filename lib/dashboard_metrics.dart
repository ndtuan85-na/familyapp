// Display-only summaries. All posting, balance and stock mutations remain in FamilyApi.
class TodayMetrics {
  const TodayMetrics(this.revenue, this.expenses, this.profit);
  final int revenue, expenses, profit;
}

int amount(dynamic value) => value is num ? value.toInt() : 0;

TodayMetrics summarizeToday(Iterable<Map<String, dynamic>> rows, DateTime today,
    DateTime? Function(dynamic) dateOf) {
  var revenue = 0, profit = 0, expenses = 0;
  String two(int n) => n.toString().padLeft(2, '0');
  final month = '${today.year}-${two(today.month)}';
  final day = '$month-${two(today.day)}';
  for (final row in rows) {
    if (row['status'] != 'posted') continue;
    if (row['kind'] == 'expense') {
      final value = amount(row['amountVnd']);
      if (row['periodType'] == 'day' && row['periodKey'] == day) {
        expenses += value;
      } else if (row['periodType'] == 'month' && row['periodKey'] == month) {
        expenses += (value / DateTime(today.year, today.month + 1, 0).day).round();
      }
      continue;
    }
    final date = dateOf(row['createdAt']);
    if (date == null || date.year != today.year || date.month != today.month || date.day != today.day) continue;
    final summary = row['summary'];
    final lines = (row['lines'] is List ? row['lines'] as List : const []).whereType<Map>();
    if (row['kind'] == 'sale') {
      final gross = summary is Map && summary['grossVnd'] is num
          ? amount(summary['grossVnd'])
          : lines.fold<int>(0, (sum, line) => sum + amount(line['total']));
      final net = gross + amount(row['surchargeVnd']) - amount(row['discountVnd']);
      revenue += net;
      profit += net - lines.fold<int>(0, (sum, line) => sum + amount(line['cogsVnd']));
    } else if (row['kind'] == 'saleReturn') {
      revenue -= amount(row['refundVnd']);
      profit += amount(row['cogsReversedVnd']) - amount(row['refundVnd']);
    } else if (row['kind'] == 'purchaseReturn') {
      profit += amount(row['profitAdjustmentVnd']);
    }
  }
  return TodayMetrics(revenue, expenses, profit - expenses);
}
