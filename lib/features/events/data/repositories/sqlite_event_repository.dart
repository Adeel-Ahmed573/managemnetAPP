import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../uc_management/domain/services/purchase_priority_service.dart';
import '../../domain/entities/event_models.dart';
import '../../domain/repositories/event_repository.dart';
import '../../domain/services/purchase_gift_service.dart';
import '../../domain/services/return_event_service.dart';

class SqliteEventRepository implements EventRepository {
  SqliteEventRepository(
    this._database, [
    this._returnEventService = const ReturnEventService(),
    this._purchaseGiftService = const PurchaseGiftService(),
    this._purchasePriorityService = const PurchasePriorityService(),
  ]);

  final AppDatabase _database;
  final ReturnEventService _returnEventService;
  final PurchaseGiftService _purchaseGiftService;
  final PurchasePriorityService _purchasePriorityService;

  @override
  Future<List<EventDefinition>> listEventDefinitions({String? type}) async {
    final rows = await _database.db.query(
      DbTables.eventDefinitions,
      where: type == null ? null : 'type = ?',
      whereArgs: type == null ? null : [type],
      orderBy: 'start_date DESC, id DESC',
    );
    return rows.map(EventDefinition.fromMap).toList();
  }

  @override
  Future<EventDefinition> createEventDefinition({
    required String type,
    required AppDate startDate,
    required AppDate endDate,
    String? note,
  }) async {
    if (endDate.isBefore(startDate)) {
      throw const ValidationException(
        'Event end date cannot be before start date.',
      );
    }
    final createdAt = AppDate.today().toIso();
    final trimmedNote = note?.trim().isEmpty == true ? null : note?.trim();

    final id = await _database.db.insert(DbTables.eventDefinitions, {
      'type': type,
      'start_date': startDate.toIso(),
      'end_date': endDate.toIso(),
      'note': trimmedNote,
      'created_at': createdAt,
    });

    return EventDefinition(
      id: id,
      type: type,
      startDate: startDate,
      endDate: endDate,
      note: trimmedNote,
      createdAt: createdAt,
    );
  }

  @override
  Future<void> updateEventDefinition(EventDefinition definition) async {
    if (definition.endDate.isBefore(definition.startDate)) {
      throw const ValidationException(
        'Event end date cannot be before start date.',
      );
    }
    await _database.db.update(
      DbTables.eventDefinitions,
      {
        'start_date': definition.startDate.toIso(),
        'end_date': definition.endDate.toIso(),
        'note': definition.note?.trim().isEmpty == true
            ? null
            : definition.note?.trim(),
      },
      where: 'id = ?',
      whereArgs: [definition.id],
    );
  }

  @override
  Future<void> deleteEventDefinition(int id) async {
    await _database.db.delete(
      DbTables.eventDefinitions,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<AccountReturnRecord?> getLatestReturnRecord(int accountId) async {
    final rows = await _database.db.query(
      DbTables.accountEvents,
      where: "account_id = ? AND type = 'return'",
      whereArgs: [accountId],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AccountReturnRecord.fromMap(rows.first);
  }

  @override
  Future<AccountReturnRecord> saveReturnRecord({
    required int accountId,
    required AppSettings settings,
    required AppDate today,
    AppDate? lastActiveDate,
    AppDate? actualActivationDate,
    AppDate? actualExpiryDate,
    String? overrideReason,
  }) async {
    final eval = _returnEventService.evaluate(
      today: today,
      settings: settings,
      lastActiveDate: lastActiveDate,
      actualActivationDate: actualActivationDate,
      actualExpiryDate: actualExpiryDate,
      overrideReason: overrideReason,
    );

    final statusStr = eval.status.name;
    final originalCalcIso = eval.workingActivationDate?.toIso() ??
        eval.expiryDate.originalCalculatedDate?.toIso();
    final trimmedReason =
        overrideReason?.trim().isEmpty == true ? null : overrideReason?.trim();

    final payload = {
      'account_id': accountId,
      'type': 'return',
      'last_active_date': lastActiveDate?.toIso(),
      'activation_date': actualActivationDate?.toIso(),
      'expiry_date': actualExpiryDate?.toIso(),
      'status': statusStr,
      'received': 0,
      'override_reason': trimmedReason,
      'original_calculated_date': originalCalcIso,
    };

    final existing = await getLatestReturnRecord(accountId);
    final int id;
    if (existing != null) {
      await _database.db.update(
        DbTables.accountEvents,
        payload,
        where: 'id = ?',
        whereArgs: [existing.id],
      );
      id = existing.id;
    } else {
      id = await _database.db.insert(DbTables.accountEvents, payload);
    }

    return AccountReturnRecord(
      id: id,
      accountId: accountId,
      lastActiveDate: lastActiveDate,
      activationDate: actualActivationDate,
      expiryDate: actualExpiryDate,
      status: statusStr,
      overrideReason: trimmedReason,
      originalCalculatedDate: AppDate.tryParse(originalCalcIso),
    );
  }

  @override
  Future<void> setPurchaseGiftReceived({
    required int accountId,
    required int eventDefinitionId,
    required bool received,
  }) async {
    final existing = await _database.db.query(
      DbTables.accountEvents,
      columns: ['id'],
      where:
          "account_id = ? AND event_definition_id = ? AND type = 'purchase_gift'",
      whereArgs: [accountId, eventDefinitionId],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      await _database.db.update(
        DbTables.accountEvents,
        {
          'received': received ? 1 : 0,
          'status': received ? 'already_received' : 'available',
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else if (received) {
      await _database.db.insert(DbTables.accountEvents, {
        'account_id': accountId,
        'event_definition_id': eventDefinitionId,
        'type': 'purchase_gift',
        'status': 'already_received',
        'received': 1,
      });
    }
  }

  @override
  Future<Set<int>> getReceivedPurchaseGiftIds(int accountId) async {
    final rows = await _database.db.query(
      DbTables.accountEvents,
      columns: ['event_definition_id'],
      where:
          "account_id = ? AND type = 'purchase_gift' AND received = 1 AND event_definition_id IS NOT NULL",
      whereArgs: [accountId],
    );
    return rows.map((r) => (r['event_definition_id'] as num).toInt()).toSet();
  }

  @override
  Future<List<ReturnTrackerItem>> listReturnTrackers({
    required AppSettings settings,
    required AppDate today,
  }) async {
    final rows = await _database.db.rawQuery('''
      SELECT
        a.id AS account_id,
        a.nickname AS account_nickname,
        m.name AS mobile_name,
        ae.id AS ae_id,
        ae.last_active_date,
        ae.activation_date,
        ae.expiry_date,
        ae.status AS ae_status,
        ae.override_reason,
        ae.original_calculated_date
      FROM ${DbTables.accounts} a
      INNER JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      LEFT JOIN (
        SELECT ae1.*
        FROM ${DbTables.accountEvents} ae1
        INNER JOIN (
          SELECT account_id, MAX(id) AS max_id
          FROM ${DbTables.accountEvents}
          WHERE type = 'return'
          GROUP BY account_id
        ) latest ON latest.max_id = ae1.id
      ) ae ON ae.account_id = a.id
      ORDER BY m.sort_order ASC, a.sort_order ASC, a.id ASC
    ''');

    return rows.map((r) {
      final accountId = (r['account_id'] as num).toInt();
      final aeId = r['ae_id'] as int?;
      final record = aeId == null
          ? null
          : AccountReturnRecord(
              id: aeId,
              accountId: accountId,
              lastActiveDate: AppDate.tryParse(r['last_active_date'] as String?),
              activationDate: AppDate.tryParse(r['activation_date'] as String?),
              expiryDate: AppDate.tryParse(r['expiry_date'] as String?),
              status: (r['ae_status'] as String?) ?? 'not_configured',
              overrideReason: r['override_reason'] as String?,
              originalCalculatedDate:
                  AppDate.tryParse(r['original_calculated_date'] as String?),
            );

      final evaluation = _returnEventService.evaluate(
        today: today,
        settings: settings,
        lastActiveDate: record?.lastActiveDate,
        actualActivationDate: record?.activationDate,
        actualExpiryDate: record?.expiryDate,
        overrideReason: record?.overrideReason,
      );

      return ReturnTrackerItem(
        accountId: accountId,
        accountNickname: r['account_nickname'] as String,
        mobileName: r['mobile_name'] as String,
        record: record,
        evaluation: evaluation,
      );
    }).toList();
  }

  @override
  Future<List<PurchasePriorityItem>> listPurchasePriorities({
    required AppSettings settings,
    required AppDate today,
  }) async {
    final giftDefs = await listEventDefinitions(type: 'purchase_gift');
    final giftWindows = giftDefs.map((e) => e.toWindow()).toList();
    final returnTrackers = await listReturnTrackers(
      settings: settings,
      today: today,
    );

    final receivedRows = await _database.db.query(
      DbTables.accountEvents,
      columns: ['account_id', 'event_definition_id'],
      where:
          "type = 'purchase_gift' AND received = 1 AND event_definition_id IS NOT NULL",
    );
    final receivedByAccount = <int, Set<int>>{};
    for (final row in receivedRows) {
      final accId = (row['account_id'] as num).toInt();
      final defId = (row['event_definition_id'] as num).toInt();
      receivedByAccount.putIfAbsent(accId, () => <int>{}).add(defId);
    }

    final items = returnTrackers.map((tracker) {
      final giftEval = _purchaseGiftService.evaluate(
        today: today,
        configuredEvents: giftWindows,
        receivedEventIds: receivedByAccount[tracker.accountId] ?? const {},
      );
      final priority = _purchasePriorityService.evaluate(
        purchaseGift: giftEval,
        returnEvent: tracker.evaluation,
      );
      return PurchasePriorityItem(
        accountId: tracker.accountId,
        accountNickname: tracker.accountNickname,
        mobileName: tracker.mobileName,
        purchaseGift: giftEval,
        returnEvent: tracker.evaluation,
        priority: priority,
      );
    }).toList();

    items.sort((a, b) => b.priority.rank.compareTo(a.priority.rank));
    return items;
  }
}
