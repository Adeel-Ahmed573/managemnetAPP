import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../domain/entities/mobile_device.dart';
import '../../domain/repositories/mobile_repository.dart';

class SqliteMobileRepository implements MobileRepository {
  SqliteMobileRepository(this._database);

  final AppDatabase _database;

  @override
  Future<List<MobileDevice>> listMobiles() async {
    final rows = await _database.db.query(
      DbTables.mobiles,
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(MobileDevice.fromMap).toList();
  }

  @override
  Future<List<MobileSummary>> listMobileSummaries({
    required String todayIso,
  }) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT
        m.id,
        m.name,
        m.mobile_index,
        m.sort_order,
        m.created_at,
        COALESCE(a_agg.account_count, 0) AS account_count,
        COALESCE(a_agg.l30, 0) AS l30,
        COALESCE(a_agg.l40, 0) AS l40,
        COALESCE(a_agg.l50, 0) AS l50,
        COALESCE(c_agg.mixed_pop, 0) AS mixed_pop,
        COALESCE(c_agg.cards, 0) AS cards,
        COALESCE(c_agg.votes, 0) AS votes,
        COALESCE(c_agg.gems, 0) AS gems,
        COALESCE(f_agg.investment, 0.0) AS investment,
        COALESCE(f_agg.income, 0.0) AS income,
        COALESCE(s_agg.ready_spins, 0) AS ready_spins
      FROM ${DbTables.mobiles} m
      LEFT JOIN (
        SELECT
          mobile_id,
          COUNT(*) AS account_count,
          SUM(CASE WHEN category = '30+' THEN 1 ELSE 0 END) AS l30,
          SUM(CASE WHEN category = '40+' THEN 1 ELSE 0 END) AS l40,
          SUM(CASE WHEN category = '50+' THEN 1 ELSE 0 END) AS l50
        FROM ${DbTables.accounts}
        GROUP BY mobile_id
      ) a_agg ON a_agg.mobile_id = m.id
      LEFT JOIN (
        SELECT
          a.mobile_id,
          SUM(CASE WHEN ct.counter = '${CollectionCounters.mixedPop}' THEN ct.amount ELSE 0 END) AS mixed_pop,
          SUM(CASE WHEN ct.counter = '${CollectionCounters.cards}' THEN ct.amount ELSE 0 END) AS cards,
          SUM(CASE WHEN ct.counter = '${CollectionCounters.votes}' THEN ct.amount ELSE 0 END) AS votes,
          SUM(CASE WHEN ct.counter = '${CollectionCounters.gems}' THEN ct.amount ELSE 0 END) AS gems
        FROM ${DbTables.collectionTransactions} ct
        INNER JOIN ${DbTables.accounts} a ON a.id = ct.account_id
        GROUP BY a.mobile_id
      ) c_agg ON c_agg.mobile_id = m.id
      LEFT JOIN (
        SELECT
          a.mobile_id,
          SUM(CASE WHEN ft.direction = 'expense' THEN ft.amount ELSE 0.0 END) AS investment,
          SUM(CASE WHEN ft.direction = 'income' THEN ft.amount ELSE 0.0 END) AS income
        FROM ${DbTables.financialTransactions} ft
        INNER JOIN ${DbTables.accounts} a ON a.id = ft.account_id
        GROUP BY a.mobile_id
      ) f_agg ON f_agg.mobile_id = m.id
      LEFT JOIN (
        SELECT
          a.mobile_id,
          COUNT(*) AS ready_spins
        FROM ${DbTables.spinRecords} sr
        INNER JOIN ${DbTables.ucCycles} uc ON uc.id = sr.cycle_id AND uc.status = 'active'
        INNER JOIN ${DbTables.accounts} a ON a.id = uc.account_id
        WHERE sr.status IN ('upcoming', 'ready')
          AND COALESCE(sr.actual_date, sr.calculated_date) <= ?
        GROUP BY a.mobile_id
      ) s_agg ON s_agg.mobile_id = m.id
      ORDER BY m.sort_order ASC, m.id ASC
      ''',
      [todayIso],
    );

    return rows.map((r) {
      return MobileSummary(
        mobile: MobileDevice.fromMap(r),
        accountCount: (r['account_count'] as num).toInt(),
        level30Count: (r['l30'] as num).toInt(),
        level40Count: (r['l40'] as num).toInt(),
        level50Count: (r['l50'] as num).toInt(),
        totalMixedPop: (r['mixed_pop'] as num).toInt(),
        totalCards: (r['cards'] as num).toInt(),
        totalVotes: (r['votes'] as num).toInt(),
        totalGems: (r['gems'] as num).toInt(),
        totalInvestment: (r['investment'] as num).toDouble(),
        totalIncome: (r['income'] as num).toDouble(),
        readySpinsCount: (r['ready_spins'] as num).toInt(),
      );
    }).toList();
  }

  @override
  Future<MobileDevice?> getMobileById(int id) async {
    final rows = await _database.db.query(
      DbTables.mobiles,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MobileDevice.fromMap(rows.first);
  }

  @override
  Future<MobileDevice> createMobile(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Mobile name cannot be empty.');
    }

    return _database.db.transaction((txn) async {
      final agg = await txn.rawQuery(
        'SELECT COALESCE(MAX(mobile_index), 0) AS max_idx, '
        'COALESCE(MAX(sort_order), -1) AS max_sort FROM ${DbTables.mobiles}',
      );
      final nextIndex = ((agg.first['max_idx'] as num?)?.toInt() ?? 0) + 1;
      final nextSort = ((agg.first['max_sort'] as num?)?.toInt() ?? -1) + 1;
      final createdAt = AppDate.today().toIso();

      final id = await txn.insert(DbTables.mobiles, {
        'name': trimmed,
        'mobile_index': nextIndex,
        'sort_order': nextSort,
        'created_at': createdAt,
      });

      return MobileDevice(
        id: id,
        name: trimmed,
        mobileIndex: nextIndex,
        sortOrder: nextSort,
        createdAt: createdAt,
      );
    });
  }

  @override
  Future<void> renameMobile(int id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Mobile name cannot be empty.');
    }
    final updated = await _database.db.update(
      DbTables.mobiles,
      {'name': trimmed},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw NotFoundException('Mobile $id not found.');
    }
  }

  @override
  Future<void> deleteMobile(
    int id, {
    int? moveAccountsToMobileId,
    bool deleteOwnedAccounts = false,
  }) async {
    await _database.db.transaction((txn) async {
      final countRes = await txn.rawQuery(
        'SELECT COUNT(*) AS cnt FROM ${DbTables.accounts} WHERE mobile_id = ?',
        [id],
      );
      final count = (countRes.first['cnt'] as num).toInt();

      if (count > 0) {
        if (moveAccountsToMobileId != null) {
          if (moveAccountsToMobileId == id) {
            throw const ValidationException(
              'Target mobile must be different from the mobile being deleted.',
            );
          }
          final maxSortRes = await txn.rawQuery(
            'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
            'FROM ${DbTables.accounts} WHERE mobile_id = ?',
            [moveAccountsToMobileId],
          );
          var nextSort =
              ((maxSortRes.first['max_sort'] as num?)?.toInt() ?? -1) + 1;

          final owned = await txn.query(
            DbTables.accounts,
            columns: ['id'],
            where: 'mobile_id = ?',
            whereArgs: [id],
            orderBy: 'sort_order ASC, id ASC',
          );
          for (final row in owned) {
            await txn.update(
              DbTables.accounts,
              {
                'mobile_id': moveAccountsToMobileId,
                'sort_order': nextSort++,
              },
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        } else if (deleteOwnedAccounts) {
          await txn.delete(
            DbTables.accounts,
            where: 'mobile_id = ?',
            whereArgs: [id],
          );
        } else {
          throw ValidationException(
            'Mobile still contains $count account(s). Move or confirm deletion first.',
          );
        }
      }

      await txn.delete(DbTables.mobiles, where: 'id = ?', whereArgs: [id]);
    });
  }
}
