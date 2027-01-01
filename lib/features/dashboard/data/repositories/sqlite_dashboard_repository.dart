import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../events/data/repositories/sqlite_event_repository.dart';
import '../../../events/domain/entities/event_models.dart';
import '../../../events/domain/services/purchase_gift_service.dart';
import '../../../events/domain/services/return_event_service.dart';
import '../../../finance/data/repositories/sqlite_finance_repository.dart';
import '../../../finance/domain/services/finance_service.dart';
import '../../../popularity/domain/services/collection_service.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../ultimate_spins/data/repositories/sqlite_spin_repository.dart';
import '../../../ultimate_spins/domain/entities/spin_models.dart';
import '../../../ultimate_spins/domain/services/priority_service.dart';

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.totalMobiles,
    required this.totalAccounts,
    required this.collections,
    required this.readyForSpinCount,
    required this.missedSpinsCount,
    required this.reloadNeededCount,
    required this.activeReturnCount,
    required this.purchaseGiftAvailableCount,
    required this.todaysSpins,
    required this.upcomingEvents,
    required this.finance,
  });

  final int totalMobiles;
  final int totalAccounts;
  final CollectionTotals collections;
  final int readyForSpinCount;
  final int missedSpinsCount;
  final int reloadNeededCount;
  final int activeReturnCount;
  final int purchaseGiftAvailableCount;
  final List<SpinTaskItem> todaysSpins;
  final List<EventDefinition> upcomingEvents;
  final FinanceSummary finance;
}

/// Computes all Dashboard KPIs using SQL aggregates (never loading every account
/// into memory) for smooth performance with 370+ accounts (Section 6).
class SqliteDashboardRepository {
  SqliteDashboardRepository(this._database);

  final AppDatabase _database;

  Future<DashboardSnapshot> loadSnapshot({
    required AppSettings settings,
    required AppDate today,
  }) async {
    final todayIso = today.toIso();
    final cutoffDateIso = today.subtractDays(settings.ucCutoffAge).toIso();

    // 1. Mobiles & Accounts counts
    final countsRes = await _database.db.rawQuery('''
      SELECT
        (SELECT COUNT(*) FROM ${DbTables.mobiles}) AS total_mobiles,
        (SELECT COUNT(*) FROM ${DbTables.accounts}) AS total_accounts
    ''');
    final totalMobiles = (countsRes.first['total_mobiles'] as num).toInt();
    final totalAccounts = (countsRes.first['total_accounts'] as num).toInt();

    // 2. Collection totals via SQL SUM
    final colRows = await _database.db.rawQuery('''
      SELECT counter, COALESCE(SUM(amount), 0) AS total
      FROM ${DbTables.collectionTransactions}
      GROUP BY counter
    ''');
    final colMap = <String, int>{
      for (final r in colRows)
        r['counter'] as String: (r['total'] as num).toInt(),
    };
    final collections = CollectionTotals(
      mixedPopularity: colMap[CollectionCounters.mixedPop] ?? 0,
      popularityCards: colMap[CollectionCounters.cards] ?? 0,
      votes: colMap[CollectionCounters.votes] ?? 0,
      gems: colMap[CollectionCounters.gems] ?? 0,
      materials: colMap[CollectionCounters.materials] ?? 0,
      grenades: colMap[CollectionCounters.grenades] ?? 0,
      molotovs: colMap[CollectionCounters.molotovs] ?? 0,
    );

    // 3. Reload needed count (active cycles where purchase_date <= cutoff)
    final reloadRows = await _database.db.rawQuery(
      '''
      SELECT COUNT(DISTINCT account_id) AS cnt
      FROM ${DbTables.ucCycles}
      WHERE status = 'active' AND purchase_date <= ?
      ''',
      [cutoffDateIso],
    );
    final reloadNeededCount = (reloadRows.first['cnt'] as num).toInt();

    // 4. Ready & missed spins + top prioritized spins due today
    final spinRepo = SqliteSpinRepository(_database);
    final readySpins = await spinRepo.listSpins(
      settings: settings,
      today: today,
      statusFilter: SpinTaskStatus.ready,
    );
    final missedSpins = await spinRepo.listSpins(
      settings: settings,
      today: today,
      statusFilter: SpinTaskStatus.missed,
    );

    // 5. Active Return & Purchase Gift available counts
    final eventRepo = SqliteEventRepository(_database);
    final priorities = await eventRepo.listPurchasePriorities(
      settings: settings,
      today: today,
    );
    final activeReturnCount = priorities
        .where(
          (p) =>
              p.returnEvent.status == ReturnEventStatus.active ||
              p.returnEvent.status == ReturnEventStatus.expiringSoon,
        )
        .length;
    final purchaseGiftAvailableCount = priorities
        .where(
          (p) =>
              p.purchaseGift.status == PurchaseGiftStatus.active ||
              p.purchaseGift.status == PurchaseGiftStatus.endingSoon,
        )
        .length;

    // 6. Active & upcoming events
    final upcomingRows = await _database.db.query(
      DbTables.eventDefinitions,
      where: 'end_date >= ?',
      whereArgs: [todayIso],
      orderBy: 'start_date ASC',
      limit: 6,
    );
    final upcomingEvents = upcomingRows.map(EventDefinition.fromMap).toList();

    // 7. Overall Finance SQL aggregate
    final finance =
        await SqliteFinanceRepository(_database).getOverallSummary();

    return DashboardSnapshot(
      totalMobiles: totalMobiles,
      totalAccounts: totalAccounts,
      collections: collections,
      readyForSpinCount: readySpins.length,
      missedSpinsCount: missedSpins.length,
      reloadNeededCount: reloadNeededCount,
      activeReturnCount: activeReturnCount,
      purchaseGiftAvailableCount: purchaseGiftAvailableCount,
      todaysSpins: readySpins.take(8).toList(),
      upcomingEvents: upcomingEvents,
      finance: finance,
    );
  }
}
