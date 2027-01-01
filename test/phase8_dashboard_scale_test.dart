import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/dashboard/data/repositories/sqlite_dashboard_repository.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('Dashboard handles empty DB and accounts with missing optional fields without crashing', () async {
    final appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    addTearDown(appDb.close);

    final settings = AppSettings.defaults();
    final today = AppDate(2027, 1, 1);
    final dashRepo = SqliteDashboardRepository(appDb);

    // Completely empty DB
    final emptySnap =
        await dashRepo.loadSnapshot(settings: settings, today: today);
    expect(emptySnap.totalMobiles, 0);
    expect(emptySnap.totalAccounts, 0);
    expect(emptySnap.finance.roiDisplay, 'N/A');

    // Account with minimal data (null UID, null number, null level, no UC date)
    final mobile = await SqliteMobileRepository(appDb).createMobile('Mobile 1');
    await SqliteAccountRepository(appDb).createAccount(
      AccountDraft(mobileId: mobile.id, nickname: 'Minimal Account'),
      settings: settings,
    );

    final snap = await dashRepo.loadSnapshot(settings: settings, today: today);
    expect(snap.totalMobiles, 1);
    expect(snap.totalAccounts, 1);
    expect(snap.reloadNeededCount, 0);
    expect(snap.finance.roiDisplay, 'N/A');
  });

  test('400-account performance benchmark: paged SQL queries & aggregates stay fast', () async {
    final appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    addTearDown(appDb.close);

    final settings = AppSettings.defaults();
    final today = AppDate(2027, 1, 1);
    final mobileRepo = SqliteMobileRepository(appDb);
    final accountRepo = SqliteAccountRepository(appDb);
    final dashRepo = SqliteDashboardRepository(appDb);

    // Seed 8 mobiles x 50 accounts = 400 accounts (exceeds 370+ requirement)
    final mobiles = <int>[];
    for (int m = 1; m <= 8; m++) {
      final mobile = await mobileRepo.createMobile('Mobile $m');
      mobiles.add(mobile.id);
    }

    final drafts = <AccountDraft>[];
    for (int i = 0; i < 400; i++) {
      final mobileId = mobiles[i % mobiles.length];
      final ageOffset = (i % 70); // mixes pre-round, 16-day, 41-day, and 60+ cutoff
      drafts.add(
        AccountDraft(
          mobileId: mobileId,
          nickname: 'Acc ${i + 1}',
          accountNumber: '${i + 1}',
          pubgUid: '510000${i.toString().padLeft(4, '0')}',
          level: 30 + (i % 35),
          initialUcQuantity: 180,
          initialUcPurchaseDate: today.subtractDays(ageOffset),
          initialUcCost: 300,
          openingMixedPop: (i + 1) * 10000,
          openingCards: i % 5,
          openingVotes: i % 10,
          openingGems: i % 4,
        ),
      );
    }

    final bulkResult = await accountRepo.bulkCreateAccounts(
      drafts,
      settings: settings,
    );
    expect(bulkResult.insertedCount, 400);

    final sw = Stopwatch()..start();
    final page1 = await accountRepo.queryAccounts(
      settings: settings,
      todayIso: today.toIso(),
      limit: 50,
      offset: 0,
    );
    final total = await accountRepo.countAccounts(
      settings: settings,
      todayIso: today.toIso(),
    );
    final summaries =
        await mobileRepo.listMobileSummaries(todayIso: today.toIso());
    final dash = await dashRepo.loadSnapshot(settings: settings, today: today);
    sw.stop();

    expect(page1.length, 50);
    expect(total, 400);
    expect(summaries.length, 8);
    expect(dash.totalAccounts, 400);
    expect(dash.totalMobiles, 8);
    expect(dash.reloadNeededCount, greaterThan(0));
    expect(dash.finance.totalInvestment, 400 * 300.0);

    // Paged query + mobile summaries + dashboard SQL aggregates must stay well under 2 seconds
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
