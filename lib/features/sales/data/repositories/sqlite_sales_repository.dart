import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';

class CardSaleRecord {
  const CardSaleRecord({
    required this.id,
    required this.accountId,
    required this.accountNickname,
    required this.mobileName,
    required this.date,
    required this.cardsSold,
    required this.totalPrice,
    this.customer,
    this.reversedBy,
    this.note,
  });

  final int id;
  final int accountId;
  final String accountNickname;
  final String mobileName;
  final AppDate date;
  final int cardsSold;
  final double totalPrice;
  final String? customer;
  final int? reversedBy;
  final String? note;

  bool get isReversed => reversedBy != null;
  bool get isReversalEntry => cardsSold < 0;

  factory CardSaleRecord.fromMap(Map<String, Object?> map) {
    return CardSaleRecord(
      id: (map['id'] as num).toInt(),
      accountId: (map['account_id'] as num).toInt(),
      accountNickname: (map['account_nickname'] as String?) ?? '',
      mobileName: (map['mobile_name'] as String?) ?? '',
      date: AppDate.parse(map['date'] as String),
      cardsSold: (map['cards_sold'] as num).toInt(),
      totalPrice: (map['total_price'] as num).toDouble(),
      customer: map['customer'] as String?,
      reversedBy: map['reversed_by'] as int?,
      note: map['note'] as String?,
    );
  }
}

abstract class SalesRepository {
  /// Atomically removes cards from the account, saves the sale record,
  /// adds income, and updates the selling balance (Section 2.10).
  Future<int> sellCards({
    required int accountId,
    required int cardsSold,
    required double totalPrice,
    required AppDate date,
    String? customer,
    String? paymentMethod,
    String? note,
  });

  /// Reverses a previous sale using non-destructive reversing entries.
  /// History is never deleted.
  Future<int> reverseSale({
    required int saleId,
    required AppDate reversalDate,
    String? reason,
  });

  Future<List<CardSaleRecord>> listSales({int? accountId});
}

class SqliteSalesRepository implements SalesRepository {
  SqliteSalesRepository(this._database);

  final AppDatabase _database;

  @override
  Future<int> sellCards({
    required int accountId,
    required int cardsSold,
    required double totalPrice,
    required AppDate date,
    String? customer,
    String? paymentMethod,
    String? note,
  }) async {
    if (cardsSold <= 0) {
      throw const ValidationException('Cards sold must be greater than 0.');
    }
    if (totalPrice < 0) {
      throw const ValidationException('Sale price cannot be negative.');
    }

    return _database.db.transaction((txn) async {
      final balRows = await txn.rawQuery(
        '''
        SELECT COALESCE(SUM(amount), 0) AS bal
        FROM ${DbTables.collectionTransactions}
        WHERE account_id = ? AND counter = ?
        ''',
        [accountId, CollectionCounters.cards],
      );
      final currentCards = (balRows.first['bal'] as num).toInt();
      if (cardsSold > currentCards) {
        throw ValidationException(
          'Cannot sell $cardsSold card(s): account only has $currentCards available.',
        );
      }

      final dateIso = date.toIso();
      final trimmedCustomer =
          customer?.trim().isEmpty == true ? null : customer?.trim();
      final trimmedNote = note?.trim().isEmpty == true ? null : note?.trim();
      final trimmedPay =
          paymentMethod?.trim().isEmpty == true ? null : paymentMethod?.trim();

      // 1. Save sale record in Sold list
      final saleId = await txn.insert(DbTables.sales, {
        'account_id': accountId,
        'date': dateIso,
        'cards_sold': cardsSold,
        'total_price': totalPrice,
        'customer': trimmedCustomer,
        'note': trimmedNote,
      });

      // 2. Remove cards from the account (negative collection ledger entry)
      await txn.insert(DbTables.collectionTransactions, {
        'account_id': accountId,
        'type': 'sale',
        'counter': CollectionCounters.cards,
        'amount': -cardsSold,
        'date': dateIso,
        'ref_id': saleId,
        'note': trimmedCustomer != null
            ? 'Sold $cardsSold card(s) to $trimmedCustomer'
            : 'Sold $cardsSold card(s)',
      });

      // 3. Add income & update selling balance
      await txn.insert(DbTables.financialTransactions, {
        'account_id': accountId,
        'date': dateIso,
        'direction': 'income',
        'category': 'card_sale',
        'amount': totalPrice,
        'payment_method': trimmedPay,
        'ref_id': saleId,
        'note': trimmedCustomer != null
            ? 'Card sale ($cardsSold) — $trimmedCustomer'
            : 'Card sale ($cardsSold)',
      });

      return saleId;
    });
  }

  @override
  Future<int> reverseSale({
    required int saleId,
    required AppDate reversalDate,
    String? reason,
  }) async {
    return _database.db.transaction((txn) async {
      final rows = await txn.query(
        DbTables.sales,
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw NotFoundException('Sale #$saleId not found.');
      }
      final orig = rows.first;
      final cardsSold = (orig['cards_sold'] as num).toInt();
      final totalPrice = (orig['total_price'] as num).toDouble();
      final accountId = (orig['account_id'] as num).toInt();
      final alreadyReversedBy = orig['reversed_by'] as int?;

      if (cardsSold < 0) {
        throw const ValidationException('Cannot reverse a reversal entry.');
      }
      if (alreadyReversedBy != null) {
        throw const DuplicateEntryException('This sale has already been reversed.');
      }

      final dateIso = reversalDate.toIso();
      final noteText = (reason != null && reason.trim().isNotEmpty)
          ? 'Reversal of sale #$saleId: ${reason.trim()}'
          : 'Reversal of sale #$saleId';

      // 1. Insert reversing sale entry (history is NEVER deleted)
      final revSaleId = await txn.insert(DbTables.sales, {
        'account_id': accountId,
        'date': dateIso,
        'cards_sold': -cardsSold,
        'total_price': -totalPrice,
        'customer': orig['customer'],
        'note': noteText,
      });

      // 2. Link original sale to reversal
      await txn.update(
        DbTables.sales,
        {'reversed_by': revSaleId},
        where: 'id = ?',
        whereArgs: [saleId],
      );

      // 3. Restore cards via reversing collection entry
      await txn.insert(DbTables.collectionTransactions, {
        'account_id': accountId,
        'type': 'sale_reversal',
        'counter': CollectionCounters.cards,
        'amount': cardsSold,
        'date': dateIso,
        'ref_id': revSaleId,
        'note': noteText,
      });

      // 4. Reverse income & selling balance via reversing financial entry
      await txn.insert(DbTables.financialTransactions, {
        'account_id': accountId,
        'date': dateIso,
        'direction': 'income',
        'category': 'card_sale_reversal',
        'amount': -totalPrice,
        'ref_id': revSaleId,
        'note': noteText,
      });

      return revSaleId;
    });
  }

  @override
  Future<List<CardSaleRecord>> listSales({int? accountId}) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT s.*, a.nickname AS account_nickname, m.name AS mobile_name
      FROM ${DbTables.sales} s
      INNER JOIN ${DbTables.accounts} a ON a.id = s.account_id
      INNER JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      ${accountId == null ? '' : 'WHERE s.account_id = ?'}
      ORDER BY s.date DESC, s.id DESC
      ''',
      accountId == null ? const [] : [accountId],
    );
    return rows.map(CardSaleRecord.fromMap).toList();
  }
}
