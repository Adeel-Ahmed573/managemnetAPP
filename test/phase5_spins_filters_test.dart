import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/errors/app_exception.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/events/data/repositories/sqlite_event_repository.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:pubg_app/features/uc_management/data/repositories/sqlite_uc_cycle_repository.dart';
import 'package:pubg_app/features/uc_management/domain/entities/uc_cycle.dart';
import 'package:pubg_app/features/ultimate_spins/data/repositories/sqlite_spin_repository.dart';
import 'package:pubg_app/features/ultimate_spins/domain/services/priority_service.dart';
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
  late SqliteSpinRepository spinRepo;
  final settings = AppSettings.defaults();

  setUp(() async {
    appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    mobileRepo = SqliteMobileRepository(appDb);
    accountRepo = SqliteAccountRepository(appDb);
    ucRepo = SqliteUcCycleRepository(appDb);
    eventRepo = SqliteEventRepository(appDb);
    spinRepo = SqliteSpinRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('completing a spin credits actual rewards atomically and blocks duplicates', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    final acc = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Spin Acc'),
      settings: settings,
    );

    final purchaseDate = AppDate(2026, 12, 1);
    await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc.id,
        purchaseDate: purchaseDate,
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );

    // Day 16 -> Round 1 Spin 1 ready on Dec 17
    final ready = await spinRepo.listSpins(
      settings: settings,
      today: AppDate(2026, 12, 17),
      statusFilter: SpinTaskStatus.ready,
    );
    expect(ready.length, 1);
    expect(ready.first.round, 1);
    expect(ready.first.spinNumber, 1);
    expect(ready.first.expectedReward.gems, 1);
    expect(ready.first.expectedReward.grenades, 1);

    // Complete with confirmed actual rewards (different from expected)
    await spinRepo.completeSpin(
      spinId: ready.first.spinId,
      actualReward: const RewardBundle(
        gems: 2,
        cards: 1,
        grenades: 1,
        molotovs: 1,
        materials: 1,
      ),
      completedDate: AppDate(2026, 12, 17),
    );

    // Second completion attempt MUST be blocked
    await expectLater(
      () => spinRepo.completeSpin(
        spinId: ready.first.spinId,
        actualReward: const RewardBundle(gems: 1),
        completedDate: AppDate(2026, 12, 17),
      ),
      throwsA(isA<DuplicateEntryException>()),
    );

    // Actual rewards (not expected) credited to collection_transactions
    final accountItems = await accountRepo.queryAccounts(
      settings: settings,
      todayIso: '2026-12-17',
    );
    expect(accountItems.single.gems, 2);
    expect(accountItems.single.cards, 1);
    expect(accountItems.single.grenades, 1);
    expect(accountItems.single.molotovs, 1);
    expect(accountItems.single.materials, 1);

    // Completed spin leaves priority list
    final completed = await spinRepo.listSpins(
      settings: settings,
      today: AppDate(2026, 12, 17),
      statusFilter: SpinTaskStatus.completed,
    );
    expect(completed.length, 1);
    expect(completed.first.priority.eligibleForPriorityList, isFalse);
  });

  test('detects out-of-window Ultimate spin warning and preserves calculated date on override', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    final acc = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Ult Acc'),
      settings: settings,
    );

    await eventRepo.createEventDefinition(
      type: 'ultimate',
      startDate: AppDate(2026, 12, 25),
      endDate: AppDate(2027, 1, 24),
    );

    await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc.id,
        purchaseDate: AppDate(2026, 12, 1),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );

    final spins = await spinRepo.listSpins(
      settings: settings,
      today: AppDate(2026, 12, 17),
      accountId: acc.id,
    );
    // Dec 17 is before Dec 25 -> flagged outside Ultimate window!
    expect(spins.first.calculatedDate, AppDate(2026, 12, 17));
    expect(spins.first.outsideUltimateWindow, isTrue);

    await spinRepo.overrideSpinDate(
      spinId: spins.first.spinId,
      newDate: AppDate(2026, 12, 25),
      reason: 'Wait for Ultimate window start',
    );

    final afterOverride = await spinRepo.listSpins(
      settings: settings,
      today: AppDate(2026, 12, 25),
      accountId: acc.id,
    );
    final first = afterOverride.firstWhere((s) => s.spinId == spins.first.spinId);
    expect(first.calculatedDate, AppDate(2026, 12, 17));
    expect(first.actualDate, AppDate(2026, 12, 25));
    expect(first.overrideReason, 'Wait for Ultimate window start');
    expect(first.outsideUltimateWindow, isFalse);
  });

  test('advanced account filters (reload needed, category, min cards, priority sort)', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    await accountRepo.createAccount(
      AccountDraft(
        mobileId: mobile.id,
        nickname: 'Old Cutoff',
        level: 55,
        openingCards: 10,
        initialUcQuantity: 180,
        initialUcPurchaseDate: AppDate(2026, 10, 1), // age > 60 on 2027-01-01
      ),
      settings: settings,
    );
    await accountRepo.createAccount(
      AccountDraft(
        mobileId: mobile.id,
        nickname: 'Tier 41',
        level: 42,
        openingCards: 2,
        initialUcQuantity: 180,
        initialUcPurchaseDate: AppDate(2026, 11, 20), // age 42 on 2027-01-01
      ),
      settings: settings,
    );

    final reloadOnly = await accountRepo.queryAccounts(
      filter: const AccountFilter(reloadNeededOnly: true),
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(reloadOnly.map((e) => e.account.nickname).toList(), ['Old Cutoff']);

    final highCards = await accountRepo.queryAccounts(
      filter: const AccountFilter(
        category: AccountCategories.level50Plus,
        minCards: 5,
      ),
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(highCards.map((e) => e.account.nickname).toList(), ['Old Cutoff']);

    final prioritySorted = await accountRepo.queryAccounts(
      filter: const AccountFilter(sortBy: AccountSortOption.priorityDesc),
      settings: settings,
      todayIso: '2027-01-01',
    );
    // 41-day tier outranks 60+ cutoff in priority sort!
    expect(prioritySorted.first.account.nickname, 'Tier 41');
  });
}
