import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/events/data/repositories/sqlite_event_repository.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:pubg_app/features/uc_management/data/repositories/sqlite_uc_cycle_repository.dart';
import 'package:pubg_app/features/uc_management/domain/entities/uc_cycle.dart';
import 'package:pubg_app/features/uc_management/domain/services/purchase_priority_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase appDb;
  late SqliteMobileRepository mobileRepo;
  late SqliteAccountRepository accountRepo;
  late SqliteUcCycleRepository ucRepo;
  late SqliteEventRepository eventRepo;
  final settings = AppSettings.defaults();

  setUp(() async {
    appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    mobileRepo = SqliteMobileRepository(appDb);
    accountRepo = SqliteAccountRepository(appDb);
    ucRepo = SqliteUcCycleRepository(appDb);
    eventRepo = SqliteEventRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('UC purchase creates new cycle atomically, preserves old cycles, logs investment & spins', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    final acc = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Acc 1'),
      settings: settings,
    );

    final giftEvent = await eventRepo.createEventDefinition(
      type: 'purchase_gift',
      startDate: AppDate(2026, 12, 26),
      endDate: AppDate(2026, 12, 31),
    );

    // Cycle 1
    final c1 = await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc.id,
        purchaseDate: AppDate(2026, 10, 1),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 280,
        paymentMethod: 'EasyPaisa',
      ),
      settings: settings,
    );
    expect(c1.totalUc, 180);

    // Cycle 2 (must NOT overwrite Cycle 1; marks Cycle 1 completed)
    final c2 = await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc.id,
        purchaseDate: AppDate(2026, 12, 28),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
        paymentMethod: 'JazzCash',
        purchaseGiftEventId: giftEvent.id,
      ),
      settings: settings,
    );

    final cycles = await ucRepo.listCyclesForAccount(acc.id);
    expect(cycles.length, 2);
    expect(cycles.first.id, c2.id);
    expect(cycles.first.status, 'active');
    expect(cycles.last.id, c1.id);
    expect(cycles.last.status, 'completed');

    // Both expenses recorded in financial_transactions
    final finRows = await appDb.db.query(
      DbTables.financialTransactions,
      where: 'account_id = ?',
      whereArgs: [acc.id],
    );
    expect(finRows.length, 2);

    // 20 spins generated for Cycle 2 (Round 1 + Round 2)
    final spinRows = await appDb.db.query(
      DbTables.spinRecords,
      where: 'cycle_id = ?',
      whereArgs: [c2.id],
    );
    expect(spinRows.length, 20);

    // Purchase Gift marked received for Acc 1
    final receivedIds = await eventRepo.getReceivedPurchaseGiftIds(acc.id);
    expect(receivedIds, contains(giftEvent.id));
  });

  test('Return tracker override preserves original calculated date & PurchasePriority ranks correctly', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    final accReady = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Ready Now'),
      settings: settings,
    );
    final accOther = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Not Ready'),
      settings: settings,
    );

    await eventRepo.createEventDefinition(
      type: 'purchase_gift',
      startDate: AppDate(2027, 1, 1),
      endDate: AppDate(2027, 1, 5),
    );

    final saved = await eventRepo.saveReturnRecord(
      accountId: accReady.id,
      settings: settings,
      today: AppDate(2027, 1, 2),
      lastActiveDate: AppDate(2026, 12, 20),
      actualActivationDate: AppDate(2026, 12, 30),
      overrideReason: 'Activated manually in game',
    );
    expect(saved.originalCalculatedDate, AppDate(2026, 12, 29));
    expect(saved.overrideReason, 'Activated manually in game');

    final priorities = await eventRepo.listPurchasePriorities(
      settings: settings,
      today: AppDate(2027, 1, 2),
    );
    expect(priorities.first.accountId, accReady.id);
    expect(priorities.first.priority.status, PurchasePriorityStatus.purchaseUcNow);
    expect(priorities.last.accountId, accOther.id);
    expect(
      priorities.last.priority.status,
      PurchasePriorityStatus.purchaseGiftAvailable,
    );
  });
}
