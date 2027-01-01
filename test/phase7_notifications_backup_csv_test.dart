import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/notifications/notification_planner.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/accounts/domain/services/account_csv_importer.dart';
import 'package:pubg_app/features/backup/data/services/backup_service.dart';
import 'package:pubg_app/features/backup/domain/services/csv_service.dart';
import 'package:pubg_app/features/events/data/repositories/sqlite_event_repository.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:pubg_app/features/uc_management/data/repositories/sqlite_uc_cycle_repository.dart';
import 'package:pubg_app/features/uc_management/domain/entities/uc_cycle.dart';
import 'package:pubg_app/features/ultimate_spins/data/repositories/sqlite_spin_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('NotificationPlanner generates reminders with account + mobile text and respects toggles', () async {
    final appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    addTearDown(appDb.close);

    final settings = AppSettings.defaults();
    final today = AppDate(2027, 1, 1);

    final mobileRepo = SqliteMobileRepository(appDb);
    final accountRepo = SqliteAccountRepository(appDb);
    final ucRepo = SqliteUcCycleRepository(appDb);
    final eventRepo = SqliteEventRepository(appDb);
    final spinRepo = SqliteSpinRepository(appDb);

    final mobile = await mobileRepo.createMobile('Mobile 3');
    final acc41 = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Account 125'),
      settings: settings,
    );
    final acc60 = await accountRepo.createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Account Old'),
      settings: settings,
    );

    // Purchase 41 days ago -> 41-day opportunity + Round 2 Spin 1 due today!
    await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc41.id,
        purchaseDate: today.subtractDays(41),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );
    // Purchase 60 days ago -> 60-day cutoff + UC reload required!
    await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc60.id,
        purchaseDate: today.subtractDays(60),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );

    await eventRepo.createEventDefinition(
      type: 'purchase_gift',
      startDate: today,
      endDate: today.addDays(3),
    );
    await eventRepo.saveReturnRecord(
      accountId: acc41.id,
      settings: settings,
      today: today,
      actualActivationDate: today.subtractDays(18), // expiring soon
    );

    final spins = await spinRepo.listSpins(settings: settings, today: today);
    final trackers =
        await eventRepo.listReturnTrackers(settings: settings, today: today);
    final priorities = await eventRepo.listPurchasePriorities(
      settings: settings,
      today: today,
    );
    final defs = await eventRepo.listEventDefinitions();

    const planner = NotificationPlanner();
    final reminders = planner.planReminders(
      today: today,
      settings: settings,
      accounts: [
        AccountCycleSnapshot(
          accountId: acc41.id,
          accountName: 'Account 125',
          mobileName: 'Mobile 3',
          activePurchaseDate: today.subtractDays(41),
        ),
        AccountCycleSnapshot(
          accountId: acc60.id,
          accountName: 'Account Old',
          mobileName: 'Mobile 3',
          activePurchaseDate: today.subtractDays(60),
        ),
      ],
      activeSpins: spins,
      returnTrackers: trackers,
      purchasePriorities: priorities,
      eventDefinitions: defs,
    );

    final types = reminders.map((r) => r.type).toSet();
    expect(types, contains(NotificationType.day41Opportunity));
    expect(types, contains(NotificationType.day60Cutoff));
    expect(types, contains(NotificationType.ucReload));
    expect(types, contains(NotificationType.ucPurchaseOpportunity));
    expect(types, contains(NotificationType.returnExpiry));
    expect(types, contains(NotificationType.firstSpin));
    expect(types, contains(NotificationType.tenthSpin));
    expect(types, contains(NotificationType.missedSpin));

    final day41Reminder = reminders
        .firstWhere((r) => r.type == NotificationType.day41Opportunity);
    expect(day41Reminder.body, contains('Account 125'));
    expect(day41Reminder.body, contains('Mobile 3'));

    // Disabling a toggle excludes that notification type
    final disabledSettings = settings.copyWith(
      notificationToggles: {
        ...settings.notificationToggles,
        NotificationType.missedSpin: false,
      },
    );
    final filtered = planner.planReminders(
      today: today,
      settings: disabledSettings,
      accounts: const [],
      activeSpins: spins,
      returnTrackers: const [],
      purchasePriorities: const [],
      eventDefinitions: const [],
    );
    expect(
      filtered.where((r) => r.type == NotificationType.missedSpin),
      isEmpty,
    );
  });

  test('BackupService creates valid SQLite backup and restores with mandatory safety copy', () async {
    final tempDir = await Directory.systemTemp.createTemp('pubg_backup_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final dbPath = p.join(tempDir.path, 'active.db');
    final backupsDir = p.join(tempDir.path, 'backups');
    final safetyDir = p.join(tempDir.path, 'safety');

    final db = await AppDatabase.openAtPath(dbPath, factory: databaseFactoryFfi);
    final mobileRepo = SqliteMobileRepository(db);
    await mobileRepo.createMobile('Original Mobile');

    final backupService = BackupService(db);
    final backupFile = await backupService.createLocalBackup(
      targetDirectory: backupsDir,
    );
    expect(await backupFile.exists(), isTrue);
    expect(
      await backupService.validateBackupFile(
        backupFile.path,
        factory: databaseFactoryFfi,
      ),
      isTrue,
    );

    // Mutate active DB after backup
    await mobileRepo.createMobile('Second Mobile After Backup');
    expect((await mobileRepo.listMobiles()).length, 2);

    // Restore backup (creates safety copy of current 2-mobile DB first!)
    final safetyPath = await backupService.restoreFromFile(
      backupFile.path,
      safetyDirectory: safetyDir,
      factory: databaseFactoryFfi,
    );
    expect(await File(safetyPath).exists(), isTrue);

    // Re-open restored DB: should have only "Original Mobile"
    final restoredDb =
        await AppDatabase.openAtPath(dbPath, factory: databaseFactoryFfi);
    final restoredMobiles = await SqliteMobileRepository(restoredDb).listMobiles();
    expect(restoredMobiles.map((m) => m.name).toList(), ['Original Mobile']);
    await restoredDb.close();

    // Safety DB preserved both mobiles!
    final safetyDb =
        await AppDatabase.openAtPath(safetyPath, factory: databaseFactoryFfi);
    final safetyMobiles = await SqliteMobileRepository(safetyDb).listMobiles();
    expect(safetyMobiles.length, 2);
    await safetyDb.close();
  });

  test('CsvService exports accounts, finance, and collections cleanly', () async {
    final appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    addTearDown(appDb.close);

    final settings = AppSettings.defaults();
    final mobile = await SqliteMobileRepository(appDb).createMobile('Mobile 1');
    final acc = await SqliteAccountRepository(appDb).createAccount(
      AccountDraft(
        mobileId: mobile.id,
        nickname: 'Exported Acc',
        pubgUid: '5999001',
        level: 48,
        openingMixedPop: 1250000,
        openingCards: 4,
        openingVotes: 9,
        openingGems: 3,
      ),
      settings: settings,
    );
    await SqliteUcCycleRepository(appDb).recordUcPurchase(
      UcPurchaseRequest(
        accountId: acc.id,
        purchaseDate: AppDate(2026, 12, 20),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );

    const csvService = CsvService();
    final accountsCsv = await csvService.buildAccountsCsv(appDb, settings);
    final financeCsv = await csvService.buildFinanceCsv(appDb);
    final collectionsCsv =
        await csvService.buildCollectionsReportCsv(appDb, settings);

    expect(accountsCsv, contains('Exported Acc'));
    expect(accountsCsv, contains('5999001'));
    expect(financeCsv, contains('uc_purchase'));
    expect(financeCsv, contains('300.00'));
    expect(collectionsCsv, contains('200000')); // 4 cards * 50,000

    // Round-trip: exported Accounts CSV parses cleanly back through AccountCsvImporter
    final reparsed = const AccountCsvImporter().parseCsv(accountsCsv);
    expect(reparsed.rows.length, 1);
    expect(reparsed.rows.single.nickname, 'Exported Acc');
    expect(reparsed.rows.single.openingMixedPop, 1250000);
    expect(reparsed.rows.single.openingCards, 4);
  });
}
