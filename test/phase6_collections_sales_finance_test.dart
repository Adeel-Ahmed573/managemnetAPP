import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/errors/app_exception.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/finance/data/repositories/sqlite_finance_repository.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/popularity/data/repositories/sqlite_collection_repository.dart';
import 'package:pubg_app/features/sales/data/repositories/sqlite_sales_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:pubg_app/features/uc_management/data/repositories/sqlite_uc_cycle_repository.dart';
import 'package:pubg_app/features/uc_management/domain/entities/uc_cycle.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase appDb;
  late SqliteMobileRepository mobileRepo;
  late SqliteAccountRepository accountRepo;
  late SqliteUcCycleRepository ucRepo;
  late SqliteCollectionRepository colRepo;
  late SqliteSalesRepository salesRepo;
  late SqliteFinanceRepository financeRepo;
  final settings = AppSettings.defaults();

  setUp(() async {
    appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    mobileRepo = SqliteMobileRepository(appDb);
    accountRepo = SqliteAccountRepository(appDb);
    ucRepo = SqliteUcCycleRepository(appDb);
    colRepo = SqliteCollectionRepository(appDb);
    salesRepo = SqliteSalesRepository(appDb);
    financeRepo = SqliteFinanceRepository(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('card sale deducts cards, logs Sold entry, adds income & selling balance atomically; reversal preserves history', () async {
    final mobile = await mobileRepo.createMobile('Mobile 1');
    final acc = await accountRepo.createAccount(
      AccountDraft(
        mobileId: mobile.id,
        nickname: 'Card Seller',
        openingCards: 10,
        openingVotes: 5,
      ),
      settings: settings,
    );

    // Cannot sell more than available
    await expectLater(
      () => salesRepo.sellCards(
        accountId: acc.id,
        cardsSold: 11,
        totalPrice: 5500,
        date: AppDate(2027, 1, 1),
      ),
      throwsA(isA<ValidationException>()),
    );

    // Sell 4 cards for 2000 PKR
    final saleId = await salesRepo.sellCards(
      accountId: acc.id,
      cardsSold: 4,
      totalPrice: 2000,
      date: AppDate(2027, 1, 1),
      customer: 'Ali',
      paymentMethod: 'EasyPaisa',
    );

    final afterSaleTotals = await colRepo.getAccountTotals(acc.id);
    expect(afterSaleTotals.popularityCards, 6);
    expect(afterSaleTotals.votes, 5); // untouched

    final finAfterSale = await financeRepo.getAccountSummary(acc.id);
    expect(finAfterSale.totalIncome, 2000);
    expect(finAfterSale.sellingBalance, 2000);
    expect(finAfterSale.roiDisplay, 'N/A'); // zero investment

    // Undo / Reverse sale — history is NEVER deleted!
    await salesRepo.reverseSale(
      saleId: saleId,
      reversalDate: AppDate(2027, 1, 2),
      reason: 'Buyer cancelled',
    );

    // Double reversal blocked
    await expectLater(
      () => salesRepo.reverseSale(
        saleId: saleId,
        reversalDate: AppDate(2027, 1, 2),
      ),
      throwsA(isA<DuplicateEntryException>()),
    );

    final afterRevTotals = await colRepo.getAccountTotals(acc.id);
    expect(afterRevTotals.popularityCards, 10);

    final finAfterRev = await financeRepo.getAccountSummary(acc.id);
    expect(finAfterRev.totalIncome, 0);
    expect(finAfterRev.sellingBalance, 0);

    // Both original sale and reversal row remain in history
    final salesList = await salesRepo.listSales(accountId: acc.id);
    expect(salesList.length, 2);
  });

  test('Finance rollups across account, mobile, overall and date-range reports', () async {
    final m1 = await mobileRepo.createMobile('Mobile 1');
    final m2 = await mobileRepo.createMobile('Mobile 2');
    final a1 = await accountRepo.createAccount(
      AccountDraft(mobileId: m1.id, nickname: 'A1', openingCards: 5),
      settings: settings,
    );
    final a2 = await accountRepo.createAccount(
      AccountDraft(mobileId: m2.id, nickname: 'A2', openingCards: 5),
      settings: settings,
    );

    // Expenses: UC purchase (300) + Prime (500) on A1; Account purchase (1200) on A2
    await ucRepo.recordUcPurchase(
      UcPurchaseRequest(
        accountId: a1.id,
        purchaseDate: AppDate(2026, 12, 15),
        quantity: 60,
        giftUc: 60,
        returnUc: 60,
        cost: 300,
      ),
      settings: settings,
    );
    await financeRepo.recordTransaction(
      accountId: a1.id,
      date: AppDate(2026, 12, 20),
      direction: 'expense',
      category: 'prime',
      amount: 500,
      paymentMethod: 'Cash',
    );
    await financeRepo.recordTransaction(
      accountId: a2.id,
      date: AppDate(2027, 1, 1),
      direction: 'expense',
      category: 'account_purchase',
      amount: 1200,
    );

    // Income: sell 3 cards on A1 for 1600 PKR
    await salesRepo.sellCards(
      accountId: a1.id,
      cardsSold: 3,
      totalPrice: 1600,
      date: AppDate(2027, 1, 1),
    );

    // Overall: Investment = 2000, Income = 1600, Net Profit = -400, ROI = -20.0%
    final overall = await financeRepo.getOverallSummary();
    expect(overall.totalInvestment, 2000);
    expect(overall.totalIncome, 1600);
    expect(overall.sellingBalance, 1600);
    expect(overall.netProfit, -400);
    expect(overall.roiDisplay, '-20.0%');

    // By mobile: M1 has +800 profit (+100% ROI), M2 has -1200 profit (-100% ROI)
    final byMobile = await financeRepo.getBreakdownByMobile();
    expect(byMobile.first.summary.netProfit, 800);
    expect(byMobile.first.summary.roiDisplay, '+100.0%');
    expect(byMobile.last.summary.netProfit, -1200);

    // Date-range report (Jan 2027 only): Inv 1200, Inc 1600, Net +400
    final janOnly = await financeRepo.getOverallSummary(
      from: AppDate(2027, 1, 1),
      to: AppDate(2027, 1, 31),
    );
    expect(janOnly.totalInvestment, 1200);
    expect(janOnly.totalIncome, 1600);
    expect(janOnly.netProfit, 400);

    // Manual collection adjustment shows in date-range collection report
    await colRepo.addManualAdjustment(
      accountId: a1.id,
      counter: CollectionCounters.mixedPop,
      delta: 500000,
      date: AppDate(2027, 1, 1),
    );
    final colRange = await colRepo.getTotalsInDateRange(
      from: AppDate(2027, 1, 1),
      to: AppDate(2027, 1, 1),
    );
    expect(colRange.mixedPopularity, 500000);
    // 5 + 5 opening cards on 2027-01-01 minus 3 sold on 2027-01-01 = +7 net
    expect(colRange.popularityCards, 7);
  });
}
