import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../domain/services/finance_service.dart';

class FinanceTransactionRecord {
  const FinanceTransactionRecord({
    required this.id,
    this.accountId,
    this.accountNickname,
    this.mobileName,
    required this.date,
    required this.direction,
    required this.category,
    required this.amount,
    this.paymentMethod,
    this.refId,
    this.note,
  });

  final int id;
  final int? accountId;
  final String? accountNickname;
  final String? mobileName;
  final AppDate date;
  final String direction;
  final String category;
  final double amount;
  final String? paymentMethod;
  final int? refId;
  final String? note;

  String get categoryLabel => switch (category) {
        'uc_purchase' => 'UC Purchase',
        'prime' => 'Prime',
        'account_purchase' => 'Account Purchase',
        'other_expense' => 'Other Expense',
        'card_sale' => 'Card Sale',
        'card_sale_reversal' => 'Card Sale Reversal',
        'other_income' => 'Other Income',
        _ => category,
      };

  factory FinanceTransactionRecord.fromMap(Map<String, Object?> map) {
    return FinanceTransactionRecord(
      id: (map['id'] as num).toInt(),
      accountId: map['account_id'] as int?,
      accountNickname: map['account_nickname'] as String?,
      mobileName: map['mobile_name'] as String?,
      date: AppDate.parse(map['date'] as String),
      direction: map['direction'] as String,
      category: map['category'] as String,
      amount: (map['amount'] as num).toDouble(),
      paymentMethod: map['payment_method'] as String?,
      refId: map['ref_id'] as int?,
      note: map['note'] as String?,
    );
  }
}

class EntityFinanceBreakdown {
  const EntityFinanceBreakdown({
    required this.entityId,
    required this.title,
    this.subtitle,
    required this.summary,
  });

  final int entityId;
  final String title;
  final String? subtitle;
  final FinanceSummary summary;
}

abstract class FinanceRepository {
  Future<int> recordTransaction({
    int? accountId,
    required AppDate date,
    required String direction,
    required String category,
    required double amount,
    String? paymentMethod,
    String? note,
  });

  Future<FinanceSummary> getOverallSummary({AppDate? from, AppDate? to});

  Future<FinanceSummary> getAccountSummary(
    int accountId, {
    AppDate? from,
    AppDate? to,
  });

  Future<List<EntityFinanceBreakdown>> getBreakdownByMobile({
    AppDate? from,
    AppDate? to,
  });

  Future<List<EntityFinanceBreakdown>> getBreakdownByAccount({
    int? mobileId,
    AppDate? from,
    AppDate? to,
  });

  Future<List<FinanceTransactionRecord>> listTransactions({
    int? accountId,
    String? direction,
    AppDate? from,
    AppDate? to,
    int limit = 250,
  });
}

class SqliteFinanceRepository implements FinanceRepository {
  SqliteFinanceRepository(this._database);

  final AppDatabase _database;

  @override
  Future<int> recordTransaction({
    int? accountId,
    required AppDate date,
    required String direction,
    required String category,
    required double amount,
    String? paymentMethod,
    String? note,
  }) async {
    if (amount < 0) {
      throw const ValidationException('Amount cannot be negative.');
    }
    return _database.db.insert(DbTables.financialTransactions, {
      'account_id': accountId,
      'date': date.toIso(),
      'direction': direction,
      'category': category,
      'amount': amount,
      'payment_method':
          paymentMethod?.trim().isEmpty == true ? null : paymentMethod?.trim(),
      'note': note?.trim().isEmpty == true ? null : note?.trim(),
    });
  }

  FinanceSummary _summaryFromRow(Map<String, Object?> row) {
    final investment = (row['investment'] as num?)?.toDouble() ?? 0.0;
    final income = (row['income'] as num?)?.toDouble() ?? 0.0;
    final sellingBalance = (row['selling_balance'] as num?)?.toDouble() ?? 0.0;
    final netProfit = income - investment;
    final roi = investment == 0 ? null : (netProfit / investment) * 100.0;
    return FinanceSummary(
      totalInvestment: investment,
      totalIncome: income,
      sellingBalance: sellingBalance,
      netProfit: netProfit,
      roiPercent: roi,
    );
  }

  ({String clause, List<Object?> args}) _dateFilter(
    String alias,
    AppDate? from,
    AppDate? to,
  ) {
    final parts = <String>[];
    final args = <Object?>[];
    if (from != null) {
      parts.add('$alias.date >= ?');
      args.add(from.toIso());
    }
    if (to != null) {
      parts.add('$alias.date <= ?');
      args.add(to.toIso());
    }
    return (clause: parts.join(' AND '), args: args);
  }

  @override
  Future<FinanceSummary> getOverallSummary({AppDate? from, AppDate? to}) async {
    final df = _dateFilter('ft', from, to);
    final where = df.clause.isEmpty ? '' : 'WHERE ${df.clause}';
    final rows = await _database.db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN ft.direction = 'expense' THEN ft.amount ELSE 0.0 END), 0.0) AS investment,
        COALESCE(SUM(CASE WHEN ft.direction = 'income' THEN ft.amount ELSE 0.0 END), 0.0) AS income,
        COALESCE(SUM(CASE WHEN ft.category IN ('card_sale', 'card_sale_reversal') THEN ft.amount ELSE 0.0 END), 0.0) AS selling_balance
      FROM ${DbTables.financialTransactions} ft
      $where
      ''',
      df.args,
    );
    return _summaryFromRow(rows.first);
  }

  @override
  Future<FinanceSummary> getAccountSummary(
    int accountId, {
    AppDate? from,
    AppDate? to,
  }) async {
    final df = _dateFilter('ft', from, to);
    final extra = df.clause.isEmpty ? '' : 'AND ${df.clause}';
    final rows = await _database.db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN ft.direction = 'expense' THEN ft.amount ELSE 0.0 END), 0.0) AS investment,
        COALESCE(SUM(CASE WHEN ft.direction = 'income' THEN ft.amount ELSE 0.0 END), 0.0) AS income,
        COALESCE(SUM(CASE WHEN ft.category IN ('card_sale', 'card_sale_reversal') THEN ft.amount ELSE 0.0 END), 0.0) AS selling_balance
      FROM ${DbTables.financialTransactions} ft
      WHERE ft.account_id = ? $extra
      ''',
      [accountId, ...df.args],
    );
    return _summaryFromRow(rows.first);
  }

  @override
  Future<List<EntityFinanceBreakdown>> getBreakdownByMobile({
    AppDate? from,
    AppDate? to,
  }) async {
    final df = _dateFilter('ft', from, to);
    final dateCond = df.clause.isEmpty ? '' : 'AND ${df.clause}';
    final rows = await _database.db.rawQuery(
      '''
      SELECT
        m.id AS entity_id,
        m.name AS title,
        COALESCE(SUM(CASE WHEN ft.direction = 'expense' THEN ft.amount ELSE 0.0 END), 0.0) AS investment,
        COALESCE(SUM(CASE WHEN ft.direction = 'income' THEN ft.amount ELSE 0.0 END), 0.0) AS income,
        COALESCE(SUM(CASE WHEN ft.category IN ('card_sale', 'card_sale_reversal') THEN ft.amount ELSE 0.0 END), 0.0) AS selling_balance
      FROM ${DbTables.mobiles} m
      LEFT JOIN ${DbTables.accounts} a ON a.mobile_id = m.id
      LEFT JOIN ${DbTables.financialTransactions} ft ON ft.account_id = a.id $dateCond
      GROUP BY m.id, m.name
      ORDER BY m.sort_order ASC, m.id ASC
      ''',
      df.args,
    );
    return rows.map((r) {
      return EntityFinanceBreakdown(
        entityId: (r['entity_id'] as num).toInt(),
        title: r['title'] as String,
        summary: _summaryFromRow(r),
      );
    }).toList();
  }

  @override
  Future<List<EntityFinanceBreakdown>> getBreakdownByAccount({
    int? mobileId,
    AppDate? from,
    AppDate? to,
  }) async {
    final df = _dateFilter('ft', from, to);
    final dateCond = df.clause.isEmpty ? '' : 'AND ${df.clause}';
    final whereMobile = mobileId == null ? '' : 'WHERE a.mobile_id = ?';
    final rows = await _database.db.rawQuery(
      '''
      SELECT
        a.id AS entity_id,
        a.nickname AS title,
        m.name AS subtitle,
        COALESCE(SUM(CASE WHEN ft.direction = 'expense' THEN ft.amount ELSE 0.0 END), 0.0) AS investment,
        COALESCE(SUM(CASE WHEN ft.direction = 'income' THEN ft.amount ELSE 0.0 END), 0.0) AS income,
        COALESCE(SUM(CASE WHEN ft.category IN ('card_sale', 'card_sale_reversal') THEN ft.amount ELSE 0.0 END), 0.0) AS selling_balance
      FROM ${DbTables.accounts} a
      INNER JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      LEFT JOIN ${DbTables.financialTransactions} ft ON ft.account_id = a.id $dateCond
      $whereMobile
      GROUP BY a.id, a.nickname, m.name
      ORDER BY m.sort_order ASC, a.sort_order ASC, a.id ASC
      ''',
      [...df.args, ?mobileId],
    );
    return rows.map((r) {
      return EntityFinanceBreakdown(
        entityId: (r['entity_id'] as num).toInt(),
        title: r['title'] as String,
        subtitle: r['subtitle'] as String?,
        summary: _summaryFromRow(r),
      );
    }).toList();
  }

  @override
  Future<List<FinanceTransactionRecord>> listTransactions({
    int? accountId,
    String? direction,
    AppDate? from,
    AppDate? to,
    int limit = 250,
  }) async {
    final clauses = <String>[];
    final args = <Object?>[];
    if (accountId != null) {
      clauses.add('ft.account_id = ?');
      args.add(accountId);
    }
    if (direction != null) {
      clauses.add('ft.direction = ?');
      args.add(direction);
    }
    if (from != null) {
      clauses.add('ft.date >= ?');
      args.add(from.toIso());
    }
    if (to != null) {
      clauses.add('ft.date <= ?');
      args.add(to.toIso());
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    final rows = await _database.db.rawQuery(
      '''
      SELECT ft.*, a.nickname AS account_nickname, m.name AS mobile_name
      FROM ${DbTables.financialTransactions} ft
      LEFT JOIN ${DbTables.accounts} a ON a.id = ft.account_id
      LEFT JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      $where
      ORDER BY ft.date DESC, ft.id DESC
      LIMIT ?
      ''',
      [...args, limit],
    );
    return rows.map(FinanceTransactionRecord.fromMap).toList();
  }
}
