class FinancialEntry {
  const FinancialEntry({
    required this.direction,
    required this.category,
    required this.amount,
  });

  /// `'expense'` or `'income'`
  final String direction;

  /// `'uc_purchase'`, `'prime'`, `'account_purchase'`, `'other_expense'`,
  /// `'card_sale'`, `'card_sale_reversal'`, `'other_income'`
  final String category;

  final double amount;
}

class FinanceSummary {
  const FinanceSummary({
    required this.totalInvestment,
    required this.totalIncome,
    required this.sellingBalance,
    required this.netProfit,
    required this.roiPercent,
  });

  static const FinanceSummary zero = FinanceSummary(
    totalInvestment: 0,
    totalIncome: 0,
    sellingBalance: 0,
    netProfit: 0,
    roiPercent: null,
  );

  final double totalInvestment;
  final double totalIncome;
  final double sellingBalance;
  final double netProfit;

  /// `null` when [totalInvestment] is 0 (no divide-by-zero).
  final double? roiPercent;

  String get roiDisplay {
    final roi = roiPercent;
    if (roi == null) return 'N/A';
    final sign = roi > 0 ? '+' : '';
    return '$sign${roi.toStringAsFixed(1)}%';
  }
}

/// Pure-Dart financial calculator (Section 2.11).
class FinanceService {
  const FinanceService();

  FinanceSummary summarize(Iterable<FinancialEntry> entries) {
    double investment = 0;
    double income = 0;
    double sellingBalance = 0;

    for (final entry in entries) {
      if (entry.direction == 'expense') {
        investment += entry.amount;
      } else if (entry.direction == 'income') {
        income += entry.amount;
        if (entry.category == 'card_sale' ||
            entry.category == 'card_sale_reversal') {
          sellingBalance += entry.amount;
        }
      }
    }

    final netProfit = income - investment;
    final double? roiPercent =
        investment == 0 ? null : (netProfit / investment) * 100.0;

    return FinanceSummary(
      totalInvestment: investment,
      totalIncome: income,
      sellingBalance: sellingBalance,
      netProfit: netProfit,
      roiPercent: roiPercent,
    );
  }
}
