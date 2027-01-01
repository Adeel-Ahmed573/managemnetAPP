import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../events/domain/services/purchase_gift_service.dart';
import '../../../events/domain/services/return_event_service.dart';
import '../../../events/domain/services/ultimate_event_service.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../uc_management/domain/services/uc_age_service.dart';
import '../../domain/entities/spin_models.dart';
import '../../domain/repositories/spin_repository.dart';
import '../../domain/services/priority_service.dart';

class SqliteSpinRepository implements SpinRepository {
  SqliteSpinRepository(
    this._database, [
    this._ucAgeService = const UcAgeService(),
    this._ultimateEventService = const UltimateEventService(),
    this._priorityService = const PriorityService(),
  ]);

  final AppDatabase _database;
  final UcAgeService _ucAgeService;
  final UltimateEventService _ultimateEventService;
  final PriorityService _priorityService;

  @override
  Future<List<SpinTaskItem>> listSpins({
    required AppSettings settings,
    required AppDate today,
    SpinTaskStatus? statusFilter,
    int? accountId,
    int? cycleId,
  }) async {
    // Load configured Ultimate windows to detect out-of-window spin warnings.
    final ultRows = await _database.db.query(
      DbTables.eventDefinitions,
      where: "type = 'ultimate'",
    );
    final ultimateWindows = ultRows
        .map(
          (r) => EventWindow(
            id: r['id'] as int,
            startDate: AppDate.parse(r['start_date'] as String),
            endDate: AppDate.parse(r['end_date'] as String),
            note: r['note'] as String?,
          ),
        )
        .toList();

    final activeUltWindow = ultimateWindows.cast<EventWindow?>().firstWhere(
          (w) =>
              w != null &&
              today.isOnOrAfter(w.startDate) &&
              today.isOnOrBefore(w.endDate),
          orElse: () => null,
        );
    final daysUntilUltEnd = activeUltWindow == null
        ? null
        : activeUltWindow.endDate.differenceInDays(today) + 1;

    final whereClauses = <String>[];
    final args = <Object?>[];
    if (accountId != null) {
      whereClauses.add('uc.account_id = ?');
      args.add(accountId);
    } else if (cycleId != null) {
      whereClauses.add('sr.cycle_id = ?');
      args.add(cycleId);
    } else {
      whereClauses.add("uc.status = 'active'");
    }
    final whereSql =
        whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';

    final rows = await _database.db.rawQuery(
      '''
      SELECT
        sr.id AS spin_id,
        sr.cycle_id,
        sr.round,
        sr.spin_number,
        sr.calculated_date,
        sr.actual_date,
        sr.status AS stored_status,
        sr.override_reason,
        sr.notes,
        uc.account_id,
        uc.purchase_date,
        a.nickname AS account_nickname,
        m.name AS mobile_name,
        exp_r.gems AS exp_gems,
        exp_r.cards AS exp_cards,
        exp_r.grenades AS exp_grenades,
        exp_r.molotovs AS exp_molotovs,
        exp_r.materials AS exp_materials,
        act_r.id AS act_id,
        act_r.gems AS act_gems,
        act_r.cards AS act_cards,
        act_r.grenades AS act_grenades,
        act_r.molotovs AS act_molotovs,
        act_r.materials AS act_materials
      FROM ${DbTables.spinRecords} sr
      INNER JOIN ${DbTables.ucCycles} uc ON uc.id = sr.cycle_id
      INNER JOIN ${DbTables.accounts} a ON a.id = uc.account_id
      INNER JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      LEFT JOIN ${DbTables.rewardTransactions} exp_r
        ON exp_r.spin_id = sr.id AND exp_r.kind = 'expected'
      LEFT JOIN ${DbTables.rewardTransactions} act_r
        ON act_r.spin_id = sr.id AND act_r.kind = 'actual'
      $whereSql
      ORDER BY COALESCE(sr.actual_date, sr.calculated_date) ASC, sr.round ASC, sr.spin_number ASC
      ''',
      args,
    );

    final items = <SpinTaskItem>[];
    for (final r in rows) {
      final purchaseDate = AppDate.parse(r['purchase_date'] as String);
      final ucAge = _ucAgeService.calculateAge(purchaseDate, today);
      final calcDate = AppDate.parse(r['calculated_date'] as String);
      final actualDate = AppDate.tryParse(r['actual_date'] as String?);
      final effectiveDate = actualDate ?? calcDate;
      final storedStatus = r['stored_status'] as String;

      final SpinTaskStatus effectiveStatus;
      if (storedStatus == 'completed') {
        effectiveStatus = SpinTaskStatus.completed;
      } else if (storedStatus == 'skipped') {
        effectiveStatus = SpinTaskStatus.skipped;
      } else if (effectiveDate == today) {
        effectiveStatus = SpinTaskStatus.ready;
      } else if (effectiveDate.isBefore(today)) {
        effectiveStatus = SpinTaskStatus.missed;
      } else {
        effectiveStatus = SpinTaskStatus.upcoming;
      }

      if (statusFilter != null && effectiveStatus != statusFilter) {
        continue;
      }

      final expectedReward = RewardBundle(
        gems: (r['exp_gems'] as num?)?.toInt() ?? 0,
        cards: (r['exp_cards'] as num?)?.toInt() ?? 0,
        grenades: (r['exp_grenades'] as num?)?.toInt() ?? 0,
        molotovs: (r['exp_molotovs'] as num?)?.toInt() ?? 0,
        materials: (r['exp_materials'] as num?)?.toInt() ?? 0,
      );

      final RewardBundle? actualReward = r['act_id'] == null
          ? null
          : RewardBundle(
              gems: (r['act_gems'] as num?)?.toInt() ?? 0,
              cards: (r['act_cards'] as num?)?.toInt() ?? 0,
              grenades: (r['act_grenades'] as num?)?.toInt() ?? 0,
              molotovs: (r['act_molotovs'] as num?)?.toInt() ?? 0,
              materials: (r['act_materials'] as num?)?.toInt() ?? 0,
            );

      final outsideUltimate = ultimateWindows.isNotEmpty &&
          !_ultimateEventService.isInsideAnyWindow(
            effectiveDate,
            ultimateWindows,
          );

      final priority = _priorityService.score(
        SpinPriorityInput(
          ucAge: ucAge,
          spinStatus: effectiveStatus,
          hasExpectedReward: !expectedReward.isEmpty,
          ultimateAvailable: activeUltWindow != null && !outsideUltimate,
          daysUntilUltimateEnd: daysUntilUltEnd,
          returnStatus: ReturnEventStatus.notConfigured,
          purchaseGiftStatus: PurchaseGiftStatus.notConfigured,
        ),
        settings,
      );

      items.add(
        SpinTaskItem(
          spinId: (r['spin_id'] as num).toInt(),
          cycleId: (r['cycle_id'] as num).toInt(),
          accountId: (r['account_id'] as num).toInt(),
          accountNickname: r['account_nickname'] as String,
          mobileName: r['mobile_name'] as String,
          purchaseDate: purchaseDate,
          ucAge: ucAge,
          round: (r['round'] as num).toInt(),
          spinNumber: (r['spin_number'] as num).toInt(),
          calculatedDate: calcDate,
          actualDate: actualDate,
          overrideReason: r['override_reason'] as String?,
          notes: r['notes'] as String?,
          storedStatus: storedStatus,
          effectiveStatus: effectiveStatus,
          expectedReward: expectedReward,
          actualReward: actualReward,
          outsideUltimateWindow: outsideUltimate,
          priority: priority,
        ),
      );
    }

    if (statusFilter == SpinTaskStatus.ready ||
        statusFilter == SpinTaskStatus.missed) {
      items.sort((a, b) {
        final cmp = b.priority.score.compareTo(a.priority.score);
        if (cmp != 0) return cmp;
        return a.effectiveDate.compareTo(b.effectiveDate);
      });
    }

    return items;
  }

  @override
  Future<void> completeSpin({
    required int spinId,
    required RewardBundle actualReward,
    required AppDate completedDate,
    String? notes,
  }) async {
    await _database.db.transaction((txn) async {
      final spinRows = await txn.rawQuery(
        '''
        SELECT sr.id, sr.status, sr.round, sr.spin_number, uc.account_id
        FROM ${DbTables.spinRecords} sr
        INNER JOIN ${DbTables.ucCycles} uc ON uc.id = sr.cycle_id
        WHERE sr.id = ?
        LIMIT 1
        ''',
        [spinId],
      );
      if (spinRows.isEmpty) {
        throw NotFoundException('Spin $spinId not found.');
      }

      // Duplicate reward guard (Section 2.8: a completed spin can only have one reward entry)
      final existingActual = await txn.query(
        DbTables.rewardTransactions,
        columns: ['id'],
        where: "spin_id = ? AND kind = 'actual'",
        whereArgs: [spinId],
        limit: 1,
      );
      if (existingActual.isNotEmpty ||
          spinRows.first['status'] == 'completed') {
        throw const DuplicateEntryException(
          'This spin already has a confirmed reward entry.',
        );
      }

      final accountId = (spinRows.first['account_id'] as num).toInt();
      final round = (spinRows.first['round'] as num).toInt();
      final spinNum = (spinRows.first['spin_number'] as num).toInt();
      final dateIso = completedDate.toIso();
      final trimmedNotes = notes?.trim().isEmpty == true ? null : notes?.trim();

      await txn.update(
        DbTables.spinRecords,
        {
          'status': 'completed',
          'actual_date': dateIso,
          'notes': ?trimmedNotes,
        },
        where: 'id = ?',
        whereArgs: [spinId],
      );

      await txn.insert(DbTables.rewardTransactions, {
        'spin_id': spinId,
        'kind': 'actual',
        'gems': actualReward.gems,
        'cards': actualReward.cards,
        'grenades': actualReward.grenades,
        'molotovs': actualReward.molotovs,
        'materials': actualReward.materials,
      });

      // Only confirmed actual rewards are added to collection totals.
      Future<void> credit(String counter, int amount) async {
        if (amount == 0) return;
        await txn.insert(DbTables.collectionTransactions, {
          'account_id': accountId,
          'type': 'spin',
          'counter': counter,
          'amount': amount,
          'date': dateIso,
          'ref_id': spinId,
          'note': 'Round $round · Spin $spinNum reward',
        });
      }

      await credit(CollectionCounters.gems, actualReward.gems);
      await credit(CollectionCounters.cards, actualReward.cards);
      await credit(CollectionCounters.grenades, actualReward.grenades);
      await credit(CollectionCounters.molotovs, actualReward.molotovs);
      await credit(CollectionCounters.materials, actualReward.materials);
    });
  }

  @override
  Future<void> overrideSpinDate({
    required int spinId,
    required AppDate newDate,
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Override reason is required.');
    }
    await _database.db.update(
      DbTables.spinRecords,
      {
        'actual_date': newDate.toIso(),
        'override_reason': trimmed,
      },
      where: 'id = ?',
      whereArgs: [spinId],
    );
  }

  @override
  Future<void> markSpinSkipped(int spinId, {String? notes}) async {
    await _database.db.update(
      DbTables.spinRecords,
      {
        'status': 'skipped',
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
      where: 'id = ?',
      whereArgs: [spinId],
    );
  }
}
