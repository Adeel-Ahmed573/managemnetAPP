import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../events/domain/services/ultimate_event_service.dart';
import '../../../rewards/domain/services/reward_service.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../domain/entities/account.dart';
import '../../domain/repositories/account_repository.dart';

class SqliteAccountRepository implements AccountRepository {
  SqliteAccountRepository(
    this._database, [
    this._ultimateEventService = const UltimateEventService(),
    this._rewardService = const RewardService(),
  ]);

  final AppDatabase _database;
  final UltimateEventService _ultimateEventService;
  final RewardService _rewardService;

  String _baseSelectSql() {
    return '''
      FROM ${DbTables.accounts} a
      INNER JOIN ${DbTables.mobiles} m ON m.id = a.mobile_id
      LEFT JOIN (
        SELECT uc1.*
        FROM ${DbTables.ucCycles} uc1
        INNER JOIN (
          SELECT account_id, MAX(id) AS max_id
          FROM ${DbTables.ucCycles}
          WHERE status = 'active'
          GROUP BY account_id
        ) latest ON latest.max_id = uc1.id
      ) uc ON uc.account_id = a.id
      LEFT JOIN (
        SELECT
          account_id,
          SUM(CASE WHEN counter = '${CollectionCounters.mixedPop}' THEN amount ELSE 0 END) AS mixed_pop,
          SUM(CASE WHEN counter = '${CollectionCounters.cards}' THEN amount ELSE 0 END) AS cards,
          SUM(CASE WHEN counter = '${CollectionCounters.votes}' THEN amount ELSE 0 END) AS votes,
          SUM(CASE WHEN counter = '${CollectionCounters.gems}' THEN amount ELSE 0 END) AS gems,
          SUM(CASE WHEN counter = '${CollectionCounters.materials}' THEN amount ELSE 0 END) AS materials,
          SUM(CASE WHEN counter = '${CollectionCounters.grenades}' THEN amount ELSE 0 END) AS grenades,
          SUM(CASE WHEN counter = '${CollectionCounters.molotovs}' THEN amount ELSE 0 END) AS molotovs
        FROM ${DbTables.collectionTransactions}
        GROUP BY account_id
      ) col ON col.account_id = a.id
      LEFT JOIN (
        SELECT
          cycle_id,
          MIN(CASE WHEN status IN ('upcoming', 'ready', 'missed')
              THEN COALESCE(actual_date, calculated_date) END) AS next_spin_date,
          SUM(CASE WHEN status IN ('upcoming', 'ready', 'missed') THEN 1 ELSE 0 END) AS pending_spins,
          MAX(CASE WHEN status = 'ready' THEN 1 ELSE 0 END) AS has_ready,
          MAX(CASE WHEN status = 'missed' THEN 1 ELSE 0 END) AS has_missed,
          MAX(CASE WHEN status = 'completed' THEN 1 ELSE 0 END) AS has_completed
        FROM ${DbTables.spinRecords}
        GROUP BY cycle_id
      ) sp ON sp.cycle_id = uc.id
      LEFT JOIN (
        SELECT ae1.account_id, ae1.status
        FROM ${DbTables.accountEvents} ae1
        INNER JOIN (
          SELECT account_id, MAX(id) AS max_id
          FROM ${DbTables.accountEvents}
          WHERE type = 'return'
          GROUP BY account_id
        ) latest_ae ON latest_ae.max_id = ae1.id
      ) ret ON ret.account_id = a.id
    ''';
  }

  ({String whereClause, List<Object?> args}) _buildWhere(
    AccountFilter filter,
    AppSettings settings,
    String todayIso,
  ) {
    final clauses = <String>[];
    final args = <Object?>[];

    if (filter.mobileId != null) {
      clauses.add('a.mobile_id = ?');
      args.add(filter.mobileId);
    }

    final q = filter.searchQuery?.trim();
    if (q != null && q.isNotEmpty) {
      clauses.add(
        '(a.nickname LIKE ? OR COALESCE(a.account_number, \'\') LIKE ? OR COALESCE(a.pubg_uid, \'\') LIKE ? OR m.name LIKE ?)',
      );
      final pattern = '%$q%';
      args.addAll([pattern, pattern, pattern, pattern]);
    }

    if (filter.category != null) {
      clauses.add('a.category = ?');
      args.add(filter.category);
    }

    if (filter.status != null) {
      clauses.add('a.status = ?');
      args.add(filter.status);
    }

    if (filter.ucLoadDateIso != null) {
      clauses.add('uc.purchase_date = ?');
      args.add(filter.ucLoadDateIso);
    }

    final today = AppDate.parse(todayIso);
    if (filter.minUcAge != null) {
      final maxPurchaseDate = today.subtractDays(filter.minUcAge!).toIso();
      clauses.add('uc.purchase_date IS NOT NULL AND uc.purchase_date <= ?');
      args.add(maxPurchaseDate);
    }
    if (filter.maxUcAge != null) {
      final minPurchaseDate = today.subtractDays(filter.maxUcAge!).toIso();
      clauses.add('uc.purchase_date IS NOT NULL AND uc.purchase_date >= ?');
      args.add(minPurchaseDate);
    }

    if (filter.reloadNeededOnly) {
      final cutoffDate = today.subtractDays(settings.ucCutoffAge).toIso();
      clauses.add('uc.purchase_date IS NOT NULL AND uc.purchase_date <= ?');
      args.add(cutoffDate);
    }

    if (filter.minMixedPop != null) {
      clauses.add('COALESCE(col.mixed_pop, 0) >= ?');
      args.add(filter.minMixedPop);
    }
    if (filter.minCards != null) {
      clauses.add('COALESCE(col.cards, 0) >= ?');
      args.add(filter.minCards);
    }
    if (filter.minVotes != null) {
      clauses.add('COALESCE(col.votes, 0) >= ?');
      args.add(filter.minVotes);
    }
    if (filter.minGems != null) {
      clauses.add('COALESCE(col.gems, 0) >= ?');
      args.add(filter.minGems);
    }

    if (filter.spinStatus != null) {
      switch (filter.spinStatus) {
        case 'ready':
          clauses.add(
            '(COALESCE(sp.has_ready, 0) = 1 OR (sp.next_spin_date IS NOT NULL AND sp.next_spin_date <= ?))',
          );
          args.add(todayIso);
        case 'missed':
          clauses.add('COALESCE(sp.has_missed, 0) = 1');
        case 'upcoming':
          clauses.add('sp.next_spin_date IS NOT NULL AND sp.next_spin_date > ?');
          args.add(todayIso);
        case 'completed':
          clauses.add(
            'COALESCE(sp.has_completed, 0) = 1 AND COALESCE(sp.pending_spins, 0) = 0',
          );
      }
    }

    if (filter.eventStatus != null) {
      clauses.add('ret.status = ?');
      args.add(filter.eventStatus);
    }

    final whereClause = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    return (whereClause: whereClause, args: args);
  }

  String _orderBySql(
    AccountSortOption sortBy,
    AppSettings settings,
    String todayIso,
  ) {
    final today = AppDate.parse(todayIso);
    final r2Date = today.subtractDays(settings.round2FirstSpinAge).toIso();
    final cutoffDate = today.subtractDays(settings.ucCutoffAge).toIso();
    final r1Date = today.subtractDays(settings.round1FirstSpinAge).toIso();

    switch (sortBy) {
      case AccountSortOption.entryOrder:
        return 'ORDER BY m.sort_order ASC, a.sort_order ASC, a.id ASC';
      case AccountSortOption.ucAgeDesc:
        return 'ORDER BY CASE WHEN uc.purchase_date IS NULL THEN 1 ELSE 0 END ASC, uc.purchase_date ASC, a.sort_order ASC';
      case AccountSortOption.nextSpinAsc:
        return 'ORDER BY CASE WHEN sp.next_spin_date IS NULL THEN 1 ELSE 0 END ASC, sp.next_spin_date ASC, a.sort_order ASC';
      case AccountSortOption.ucExpiryAsc:
        return 'ORDER BY CASE WHEN uc.purchase_date IS NULL THEN 1 ELSE 0 END ASC, uc.purchase_date ASC, a.sort_order ASC';
      case AccountSortOption.levelDesc:
        return 'ORDER BY COALESCE(a.level, 0) DESC, a.sort_order ASC';
      case AccountSortOption.priorityDesc:
        return '''
          ORDER BY
            CASE
              WHEN uc.purchase_date IS NULL THEN 0
              WHEN uc.purchase_date <= '$cutoffDate' THEN 1
              WHEN uc.purchase_date <= '$r2Date' THEN 100
              WHEN uc.purchase_date <= '$r1Date' THEN 60
              ELSE 20
            END +
            CASE WHEN sp.next_spin_date IS NOT NULL AND sp.next_spin_date <= '$todayIso' THEN 50 ELSE 0 END DESC,
            a.sort_order ASC
        ''';
    }
  }

  @override
  Future<List<AccountListItem>> queryAccounts({
    AccountFilter filter = const AccountFilter(),
    required AppSettings settings,
    required String todayIso,
    int limit = 50,
    int offset = 0,
  }) async {
    final built = _buildWhere(filter, settings, todayIso);
    final orderSql = _orderBySql(filter.sortBy, settings, todayIso);

    final rows = await _database.db.rawQuery(
      '''
      SELECT
        a.*,
        m.name AS mobile_name,
        uc.purchase_date AS active_purchase_date,
        (COALESCE(uc.quantity, 0) + COALESCE(uc.gift_uc, 0) + COALESCE(uc.return_uc, 0)) AS active_uc_total,
        sp.next_spin_date,
        COALESCE(sp.pending_spins, 0) AS pending_spins,
        COALESCE(col.mixed_pop, 0) AS mixed_pop,
        COALESCE(col.cards, 0) AS cards,
        COALESCE(col.votes, 0) AS votes,
        COALESCE(col.gems, 0) AS gems,
        COALESCE(col.materials, 0) AS materials,
        COALESCE(col.grenades, 0) AS grenades,
        COALESCE(col.molotovs, 0) AS molotovs,
        ret.status AS return_status
      ${_baseSelectSql()}
      ${built.whereClause}
      $orderSql
      LIMIT ? OFFSET ?
      ''',
      [...built.args, limit, offset],
    );

    return rows.map((r) {
      final purchaseIso = r['active_purchase_date'] as String?;
      return AccountListItem(
        account: Account.fromMap(r),
        mobileName: r['mobile_name'] as String,
        activePurchaseDate: AppDate.tryParse(purchaseIso),
        activeUcTotal:
            purchaseIso == null ? null : (r['active_uc_total'] as num).toInt(),
        nextSpinDate: AppDate.tryParse(r['next_spin_date'] as String?),
        mixedPop: (r['mixed_pop'] as num).toInt(),
        cards: (r['cards'] as num).toInt(),
        votes: (r['votes'] as num).toInt(),
        gems: (r['gems'] as num).toInt(),
        materials: (r['materials'] as num).toInt(),
        grenades: (r['grenades'] as num).toInt(),
        molotovs: (r['molotovs'] as num).toInt(),
        returnStatus: r['return_status'] as String?,
        pendingSpinsCount: (r['pending_spins'] as num).toInt(),
      );
    }).toList();
  }

  @override
  Future<int> countAccounts({
    AccountFilter filter = const AccountFilter(),
    required AppSettings settings,
    required String todayIso,
  }) async {
    final built = _buildWhere(filter, settings, todayIso);
    final rows = await _database.db.rawQuery(
      'SELECT COUNT(*) AS cnt ${_baseSelectSql()} ${built.whereClause}',
      built.args,
    );
    return (rows.first['cnt'] as num).toInt();
  }

  @override
  Future<Account?> getAccountById(int id) async {
    final rows = await _database.db.query(
      DbTables.accounts,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Account.fromMap(rows.first);
  }

  @override
  Future<Account> createAccount(
    AccountDraft draft, {
    required AppSettings settings,
  }) async {
    return _database.db.transaction((txn) async {
      return _insertAccountInTxn(txn, draft, settings);
    });
  }

  Future<Account> _insertAccountInTxn(
    Transaction txn,
    AccountDraft draft,
    AppSettings settings,
  ) async {
    final nickname = draft.nickname.trim();
    if (nickname.isEmpty) {
      throw const ValidationException('Account name cannot be empty.');
    }

    final normalizedUid =
        (draft.pubgUid == null || draft.pubgUid!.trim().isEmpty)
            ? null
            : draft.pubgUid!.trim();
    final normalizedNum =
        (draft.accountNumber == null || draft.accountNumber!.trim().isEmpty)
            ? null
            : draft.accountNumber!.trim();
    final normalizedNotes =
        (draft.notes == null || draft.notes!.trim().isEmpty)
            ? null
            : draft.notes!.trim();

    if (normalizedUid != null) {
      final existing = await txn.query(
        DbTables.accounts,
        columns: ['id', 'nickname'],
        where: 'pubg_uid = ?',
        whereArgs: [normalizedUid],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw DuplicateEntryException(
          'PUBG UID "$normalizedUid" already exists on account '
          '"${existing.first['nickname']}".',
        );
      }
    }

    final maxSortRes = await txn.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
      'FROM ${DbTables.accounts} WHERE mobile_id = ?',
      [draft.mobileId],
    );
    final nextSort =
        ((maxSortRes.first['max_sort'] as num?)?.toInt() ?? -1) + 1;
    final createdAt = AppDate.today().toIso();
    final category =
        draft.category ?? AccountCategories.suggestForLevel(draft.level);

    final id = await txn.insert(DbTables.accounts, {
      'mobile_id': draft.mobileId,
      'sort_order': nextSort,
      'nickname': nickname,
      'account_number': normalizedNum,
      'pubg_uid': normalizedUid,
      'level': draft.level,
      'category': category,
      'status': draft.status,
      'notes': normalizedNotes,
      'created_at': createdAt,
    });

    // Opening collection balances (Section 2.9: counter = sum of transactions)
    Future<void> addOpening(String counter, int amount) async {
      if (amount == 0) return;
      await txn.insert(DbTables.collectionTransactions, {
        'account_id': id,
        'type': 'opening',
        'counter': counter,
        'amount': amount,
        'date': createdAt,
        'note': 'Opening balance',
      });
    }

    await addOpening(CollectionCounters.mixedPop, draft.openingMixedPop);
    await addOpening(CollectionCounters.cards, draft.openingCards);
    await addOpening(CollectionCounters.votes, draft.openingVotes);
    await addOpening(CollectionCounters.gems, draft.openingGems);

    // Optional initial UC cycle when current UC + purchase date are entered
    if (draft.initialUcPurchaseDate != null) {
      int? costTxId;
      if (draft.initialUcCost != null && draft.initialUcCost! > 0) {
        costTxId = await txn.insert(DbTables.financialTransactions, {
          'account_id': id,
          'date': draft.initialUcPurchaseDate!.toIso(),
          'direction': 'expense',
          'category': 'uc_purchase',
          'amount': draft.initialUcCost!,
          'note': 'Initial UC cycle',
        });
      }

      final cycleId = await txn.insert(DbTables.ucCycles, {
        'account_id': id,
        'purchase_date': draft.initialUcPurchaseDate!.toIso(),
        'quantity': draft.initialUcQuantity ?? 0,
        'gift_uc': 0,
        'return_uc': 0,
        'cost_transaction_id': costTxId,
        'status': 'active',
        'notes': 'Initial UC on account creation',
        'created_at': createdAt,
      });

      final planned = _ultimateEventService.generateCycleSchedule(
        purchaseDate: draft.initialUcPurchaseDate!,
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
    }

    return Account(
      id: id,
      mobileId: draft.mobileId,
      sortOrder: nextSort,
      nickname: nickname,
      accountNumber: normalizedNum,
      pubgUid: normalizedUid,
      level: draft.level,
      category: category,
      status: draft.status,
      notes: normalizedNotes,
      createdAt: createdAt,
    );
  }

  @override
  Future<void> updateAccount(Account account) async {
    final nickname = account.nickname.trim();
    if (nickname.isEmpty) {
      throw const ValidationException('Account name cannot be empty.');
    }
    final normalizedUid =
        (account.pubgUid == null || account.pubgUid!.trim().isEmpty)
            ? null
            : account.pubgUid!.trim();

    if (normalizedUid != null) {
      final existing = await _database.db.query(
        DbTables.accounts,
        columns: ['id', 'nickname'],
        where: 'pubg_uid = ? AND id != ?',
        whereArgs: [normalizedUid, account.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw DuplicateEntryException(
          'PUBG UID "$normalizedUid" already belongs to "${existing.first['nickname']}".',
        );
      }
    }

    await _database.db.update(
      DbTables.accounts,
      {
        'nickname': nickname,
        'account_number': account.accountNumber?.trim().isEmpty == true
            ? null
            : account.accountNumber?.trim(),
        'pubg_uid': normalizedUid,
        'level': account.level,
        'category': account.category,
        'status': account.status,
        'notes': account.notes?.trim().isEmpty == true
            ? null
            : account.notes?.trim(),
      },
      where: 'id = ?',
      whereArgs: [account.id],
    );
  }

  @override
  Future<void> deleteAccount(int id) async {
    await _database.db.delete(
      DbTables.accounts,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> moveAccountToMobile(int accountId, int targetMobileId) async {
    await _database.db.transaction((txn) async {
      final maxSortRes = await txn.rawQuery(
        'SELECT COALESCE(MAX(sort_order), -1) AS max_sort '
        'FROM ${DbTables.accounts} WHERE mobile_id = ?',
        [targetMobileId],
      );
      final nextSort =
          ((maxSortRes.first['max_sort'] as num?)?.toInt() ?? -1) + 1;

      final updated = await txn.update(
        DbTables.accounts,
        {
          'mobile_id': targetMobileId,
          'sort_order': nextSort,
        },
        where: 'id = ?',
        whereArgs: [accountId],
      );
      if (updated == 0) {
        throw NotFoundException('Account $accountId not found.');
      }
    });
  }

  @override
  Future<void> reorderAccountsInMobile(
    int mobileId,
    List<int> orderedAccountIds,
  ) async {
    await _database.db.transaction((txn) async {
      for (int i = 0; i < orderedAccountIds.length; i++) {
        await txn.update(
          DbTables.accounts,
          {'sort_order': i},
          where: 'id = ? AND mobile_id = ?',
          whereArgs: [orderedAccountIds[i], mobileId],
        );
      }
    });
  }

  @override
  Future<Set<String>> findExistingUids(Iterable<String> uids) async {
    final cleaned = uids
        .map((u) => u.trim())
        .where((u) => u.isNotEmpty)
        .toSet()
        .toList();
    if (cleaned.isEmpty) return const {};

    final existing = <String>{};
    // Chunk IN clauses to stay safely below SQLite parameter limit
    const chunkSize = 400;
    for (int i = 0; i < cleaned.length; i += chunkSize) {
      final chunk = cleaned.sublist(
        i,
        i + chunkSize > cleaned.length ? cleaned.length : i + chunkSize,
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _database.db.rawQuery(
        'SELECT pubg_uid FROM ${DbTables.accounts} WHERE pubg_uid IN ($placeholders)',
        chunk,
      );
      for (final r in rows) {
        final uid = r['pubg_uid'] as String?;
        if (uid != null) existing.add(uid);
      }
    }
    return existing;
  }

  @override
  Future<BulkImportResult> bulkCreateAccounts(
    List<AccountDraft> drafts, {
    required AppSettings settings,
    bool skipDuplicates = true,
  }) async {
    final existingUids = await findExistingUids(
      drafts.map((d) => d.pubgUid ?? ''),
    );
    final seenInBatch = <String>{};
    final skippedDuplicates = <String>[];
    final errors = <String>[];
    int inserted = 0;

    await _database.db.transaction((txn) async {
      for (int i = 0; i < drafts.length; i++) {
        final draft = drafts[i];
        final uid = draft.pubgUid?.trim();
        if (uid != null && uid.isNotEmpty) {
          if (existingUids.contains(uid) || seenInBatch.contains(uid)) {
            if (skipDuplicates) {
              skippedDuplicates.add(uid);
              continue;
            } else {
              throw DuplicateEntryException('Duplicate PUBG UID: $uid');
            }
          }
          seenInBatch.add(uid);
        }

        try {
          await _insertAccountInTxn(txn, draft, settings);
          inserted++;
        } catch (e) {
          errors.add('Row ${i + 1} (${draft.nickname}): $e');
        }
      }
    });

    return BulkImportResult(
      insertedCount: inserted,
      skippedDuplicateUids: skippedDuplicates,
      errors: errors,
    );
  }
}
