import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/errors/app_exception.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/accounts/domain/services/account_csv_importer.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase appDb;
  late SqliteMobileRepository mobileRepo;
  late SqliteAccountRepository accountRepo;
  final settings = AppSettings.defaults();

  setUp(() async {
    appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    mobileRepo = SqliteMobileRepository(appDb);
    accountRepo = SqliteAccountRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('Mobile CRUD: create, rename, SQL summaries, safe delete with move', () async {
    final m1 = await mobileRepo.createMobile('Mobile 1');
    final m2 = await mobileRepo.createMobile('Mobile 2');
    await mobileRepo.renameMobile(m2.id, 'Redmi Note');

    await accountRepo.createAccount(
      AccountDraft(
        mobileId: m1.id,
        nickname: 'Alpha',
        pubgUid: '500001',
        level: 45,
        openingMixedPop: 1250000,
        openingCards: 3,
        openingVotes: 7,
        openingGems: 2,
      ),
      settings: settings,
    );

    // Deleting m1 without moving or confirming fails safely
    await expectLater(
      () => mobileRepo.deleteMobile(m1.id),
      throwsA(isA<ValidationException>()),
    );

    final summaries = await mobileRepo.listMobileSummaries(todayIso: '2027-01-01');
    expect(summaries.length, 2);
    expect(summaries.first.accountCount, 1);
    expect(summaries.first.level40Count, 1);
    expect(summaries.first.totalMixedPop, 1250000);
    expect(summaries.first.totalCards, 3);
    expect(summaries.first.totalVotes, 7);
    expect(summaries.first.totalGems, 2);

    // Delete m1 while moving accounts to m2
    await mobileRepo.deleteMobile(m1.id, moveAccountsToMobileId: m2.id);
    final afterDelete = await mobileRepo.listMobileSummaries(todayIso: '2027-01-01');
    expect(afterDelete.length, 1);
    expect(afterDelete.first.mobile.name, 'Redmi Note');
    expect(afterDelete.first.accountCount, 1);
    expect(afterDelete.first.totalCards, 3);
  });

  test('Account reorder persists entry order and move preserves all history', () async {
    final m1 = await mobileRepo.createMobile('Mobile 1');
    final m2 = await mobileRepo.createMobile('Mobile 2');

    final a1 = await accountRepo.createAccount(
      AccountDraft(
        mobileId: m1.id,
        nickname: 'First',
        pubgUid: '510001',
        initialUcQuantity: 180,
        initialUcPurchaseDate: AppDate(2026, 12, 1),
        initialUcCost: 500,
        openingCards: 5,
      ),
      settings: settings,
    );
    final a2 = await accountRepo.createAccount(
      AccountDraft(mobileId: m1.id, nickname: 'Second', pubgUid: '510002'),
      settings: settings,
    );

    // Reorder: Second before First
    await accountRepo.reorderAccountsInMobile(m1.id, [a2.id, a1.id]);
    final reordered = await accountRepo.queryAccounts(
      filter: AccountFilter(mobileId: m1.id),
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(reordered.map((e) => e.account.nickname).toList(), ['Second', 'First']);

    // Move First to m2 — cycles, spins, collections, finance must stay intact!
    await accountRepo.moveAccountToMobile(a1.id, m2.id);
    final movedList = await accountRepo.queryAccounts(
      filter: AccountFilter(mobileId: m2.id),
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(movedList.length, 1);
    expect(movedList.first.account.nickname, 'First');
    expect(movedList.first.cards, 5);
    expect(movedList.first.activePurchaseDate, AppDate(2026, 12, 1));
    expect(movedList.first.pendingSpinsCount, 20);

    final finRows = await appDb.db.query(
      DbTables.financialTransactions,
      where: 'account_id = ?',
      whereArgs: [a1.id],
    );
    expect(finRows.length, 1);
    expect(finRows.first['amount'], 500.0);
  });

  test('CSV import & bulk add validate duplicate UIDs and never delete existing', () async {
    final m1 = await mobileRepo.createMobile('Mobile 1');
    await accountRepo.createAccount(
      AccountDraft(mobileId: m1.id, nickname: 'Existing', pubgUid: '555001'),
      settings: settings,
    );

    const csvText = '''
nickname,account_number,pubg_uid,level,mixed_popularity,cards,votes,gems,purchase_date,current_uc
Acc Dup DB,10,555001,42,500K,2,5,1,2026-12-10,180
Acc Good 1,11,555002,51,1.25M,4,10,3,2026-12-12,180
Acc Dup File,12,555002,35,100K,1,0,0,,
Acc Good 2,13,,38,250K,0,2,0,,
''';

    const importer = AccountCsvImporter();
    final existingUids = await accountRepo.findExistingUids(['555001', '555002']);
    final parsed = importer.parseCsv(csvText, existingUids: existingUids);

    expect(parsed.validUniqueRows.length, 2);
    expect(parsed.duplicateRows.length, 2);

    final result = await accountRepo.bulkCreateAccounts(
      parsed.validUniqueRows.map((r) => r.toDraft(m1.id)).toList(),
      settings: settings,
    );
    expect(result.insertedCount, 2);

    final total = await accountRepo.countAccounts(
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(total, 3); // Existing + 2 newly imported; nothing deleted!

    final list = await accountRepo.queryAccounts(
      filter: const AccountFilter(searchQuery: '555002'),
      settings: settings,
      todayIso: '2027-01-01',
    );
    expect(list.single.mixedPop, 1250000);
    expect(list.single.account.category, AccountCategories.level50Plus);
  });
}
