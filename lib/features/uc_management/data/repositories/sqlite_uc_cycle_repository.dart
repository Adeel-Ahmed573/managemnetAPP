import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../events/domain/services/ultimate_event_service.dart';
import '../../../rewards/domain/services/reward_service.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../domain/entities/uc_cycle.dart';
import '../../domain/repositories/uc_cycle_repository.dart';

class SqliteUcCycleRepository implements UcCycleRepository {
  SqliteUcCycleRepository(
    this._database, [
    this._ultimateEventService = const UltimateEventService(),
    this._rewardService = const RewardService(),
  ]);

  final AppDatabase _database;
  final UltimateEventService _ultimateEventService;
  final RewardService _rewardService;

  @override
  Future<UcCycle> recordUcPurchase(
    UcPurchaseRequest request, {
    required AppSettings settings,
  }) async {
    if (request.quantity < 0 ||
        request.giftUc < 0 ||
        request.returnUc < 0 ||
        request.cost < 0) {
      throw const ValidationException(
        'UC quantities and cost cannot be negative.',
      );
    }

    return _database.db.transaction((txn) async {
      final createdAt = AppDate.today().toIso();
      final purchaseIso = request.purchaseDate.toIso();
      final notes =
          request.notes?.trim().isEmpty == true ? null : request.notes?.trim();
      final paymentMethod = request.paymentMethod?.trim().isEmpty == true
          ? null
          : request.paymentMethod?.trim();

      // 1. Mark previous active cycles as completed (old cycles are NEVER overwritten).
      await txn.update(
        DbTables.ucCycles,
        {'status': 'completed'},
        where: "account_id = ? AND status = 'active'",
        whereArgs: [request.accountId],
      );

      // 2. Insert financial expense automatically into account investment.
      final costTxId = await txn.insert(DbTables.financialTransactions, {
        'account_id': request.accountId,
        'date': purchaseIso,
        'direction': 'expense',
        'category': 'uc_purchase',
        'amount': request.cost,
        'payment_method': paymentMethod,
        'note': notes ??
            'UC Purchase: ${request.quantity}+${request.giftUc}+${request.returnUc}=${request.totalUc} UC',
      });

      // 3. Create the new active UC cycle.
      final cycleId = await txn.insert(DbTables.ucCycles, {
        'account_id': request.accountId,
        'purchase_date': purchaseIso,
        'quantity': request.quantity,
        'gift_uc': request.giftUc,
        'return_uc': request.returnUc,
        'cost_transaction_id': costTxId,
        'status': 'active',
        'notes': notes,
        'created_at': createdAt,
      });

      // Link ref_id on the financial transaction back to the cycle.
      await txn.update(
        DbTables.financialTransactions,
        {'ref_id': cycleId},
        where: 'id = ?',
        whereArgs: [costTxId],
      );

      // 4. Generate Round 1 & Round 2 spin schedule + expected reward entries.
      final planned = _ultimateEventService.generateCycleSchedule(
        purchaseDate: request.purchaseDate,
        settings: settings,
      );
      for (final spin in planned) {
        final spinId = await txn.insert(DbTables.spinRecords, {
          'cycle_id': cycleId,
          'round': spin.round,
          'spin_number': spin.spinNumber,
          'calculated_date': spin.calculatedDate.toIso(),
          'status': 'upcoming',
        });

        final expected = _rewardService.expectedForSpin(
          round: spin.round,
          spinNumber: spin.spinNumber,
          settings: settings,
        );
        if (!expected.isEmpty) {
          await txn.insert(DbTables.rewardTransactions, {
            'spin_id': spinId,
            'kind': 'expected',
            'gems': expected.gems,
            'cards': expected.cards,
            'grenades': expected.grenades,
            'molotovs': expected.molotovs,
            'materials': expected.materials,
          });
        }
      }

      // 5. If Purchase Gift event ID was passed & gift UC received, mark received.
      if (request.purchaseGiftEventId != null && request.giftUc > 0) {
        final existing = await txn.query(
          DbTables.accountEvents,
          columns: ['id'],
          where:
              "account_id = ? AND event_definition_id = ? AND type = 'purchase_gift'",
          whereArgs: [request.accountId, request.purchaseGiftEventId],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          await txn.update(
            DbTables.accountEvents,
            {'received': 1, 'status': 'already_received', 'cycle_id': cycleId},
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
        } else {
          await txn.insert(DbTables.accountEvents, {
            'account_id': request.accountId,
            'event_definition_id': request.purchaseGiftEventId,
            'cycle_id': cycleId,
            'type': 'purchase_gift',
            'status': 'already_received',
            'received': 1,
          });
        }
      }

      return UcCycle(
        id: cycleId,
        accountId: request.accountId,
        purchaseDate: request.purchaseDate,
        quantity: request.quantity,
        giftUc: request.giftUc,
        returnUc: request.returnUc,
        costTransactionId: costTxId,
        costAmount: request.cost,
        paymentMethod: paymentMethod,
        status: 'active',
        notes: notes,
        createdAt: createdAt,
      );
    });
  }

  @override
  Future<List<UcCycle>> listCyclesForAccount(int accountId) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT uc.*, ft.amount AS cost_amount, ft.payment_method
      FROM ${DbTables.ucCycles} uc
      LEFT JOIN ${DbTables.financialTransactions} ft ON ft.id = uc.cost_transaction_id
      WHERE uc.account_id = ?
      ORDER BY uc.purchase_date DESC, uc.id DESC
      ''',
      [accountId],
    );
    return rows.map(UcCycle.fromMap).toList();
  }

  @override
  Future<UcCycle?> getActiveCycleForAccount(int accountId) async {
    final rows = await _database.db.rawQuery(
      '''
      SELECT uc.*, ft.amount AS cost_amount, ft.payment_method
      FROM ${DbTables.ucCycles} uc
      LEFT JOIN ${DbTables.financialTransactions} ft ON ft.id = uc.cost_transaction_id
      WHERE uc.account_id = ? AND uc.status = 'active'
      ORDER BY uc.id DESC
      LIMIT 1
      ''',
      [accountId],
    );
    if (rows.isEmpty) return null;
    return UcCycle.fromMap(rows.first);
  }

  @override
  Future<void> updateCycleStatus(int cycleId, String status) async {
    await _database.db.update(
      DbTables.ucCycles,
      {'status': status},
      where: 'id = ?',
      whereArgs: [cycleId],
    );
  }
}
