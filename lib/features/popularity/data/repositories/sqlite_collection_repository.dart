import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utilities/app_date.dart';
import '../../domain/services/collection_service.dart';

class CollectionTransaction {
  const CollectionTransaction({
    required this.id,
    required this.accountId,
    required this.type,
    required this.counter,
    required this.amount,
    required this.date,
    this.refId,
    this.note,
  });

  final int id;
  final int accountId;
  final String type;
  final String counter;
  final int amount;
  final AppDate date;
  final int? refId;
  final String? note;

  factory CollectionTransaction.fromMap(Map<String, Object?> map) {
    return CollectionTransaction(
      id: (map['id'] as num).toInt(),
      accountId: (map['account_id'] as num).toInt(),
      type: map['type'] as String,
      counter: map['counter'] as String,
      amount: (map['amount'] as num).toInt(),
      date: AppDate.parse(map['date'] as String),
      refId: map['ref_id'] as int?,
      note: map['note'] as String?,
    );
  }
}

abstract class CollectionRepository {
  Future<CollectionTotals> getAccountTotals(int accountId);
  Future<CollectionTotals> getTotalsInDateRange({
    required AppDate from,
    required AppDate to,
  });
  Future<List<CollectionTransaction>> listAccountTransactions(
    int accountId, {
    String? counter,
    int limit = 100,
  });
  Future<void> addManualAdjustment({
    required int accountId,
    required String counter,
    required int delta,
    required AppDate date,
    String? note,
  });
}

class SqliteCollectionRepository implements CollectionRepository {
  SqliteCollectionRepository(this._database);

  final AppDatabase _database;

  @override
  Future<CollectionTotals> getAccountTotals(int accountId) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT counter, COALESCE(SUM(amount), 0) AS total
      FROM ${DbTables.collectionTransactions}
      WHERE account_id = ?
      GROUP BY counter
      ''',
      [accountId],
    );
    return _rowsToTotals(rows);
  }

  @override
  Future<CollectionTotals> getTotalsInDateRange({
    required AppDate from,
    required AppDate to,
  }) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT counter, COALESCE(SUM(amount), 0) AS total
      FROM ${DbTables.collectionTransactions}
      WHERE date >= ? AND date <= ?
      GROUP BY counter
      ''',
      [from.toIso(), to.toIso()],
    );
    return _rowsToTotals(rows);
  }

  CollectionTotals _rowsToTotals(List<Map<String, Object?>> rows) {
    final map = <String, int>{
      for (final r in rows) r['counter'] as String: (r['total'] as num).toInt(),
    };
    return CollectionTotals(
      mixedPopularity: map[CollectionCounters.mixedPop] ?? 0,
      popularityCards: map[CollectionCounters.cards] ?? 0,
      votes: map[CollectionCounters.votes] ?? 0,
      gems: map[CollectionCounters.gems] ?? 0,
      materials: map[CollectionCounters.materials] ?? 0,
      grenades: map[CollectionCounters.grenades] ?? 0,
      molotovs: map[CollectionCounters.molotovs] ?? 0,
    );
  }

  @override
  Future<List<CollectionTransaction>> listAccountTransactions(
    int accountId, {
    String? counter,
    int limit = 100,
  }) async {
    final rows = await _database.db.query(
      DbTables.collectionTransactions,
      where: counter == null
          ? 'account_id = ?'
          : 'account_id = ? AND counter = ?',
      whereArgs: counter == null ? [accountId] : [accountId, counter],
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
    return rows.map(CollectionTransaction.fromMap).toList();
  }

  @override
  Future<void> addManualAdjustment({
    required int accountId,
    required String counter,
    required int delta,
    required AppDate date,
    String? note,
  }) async {
    if (delta == 0) return;
    await _database.db.insert(DbTables.collectionTransactions, {
      'account_id': accountId,
      'type': 'adjustment',
      'counter': counter,
      'amount': delta,
      'date': date.toIso(),
      'note': note?.trim().isEmpty == true ? 'Manual adjustment' : note?.trim(),
    });
  }
}
