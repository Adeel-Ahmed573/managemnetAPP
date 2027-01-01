import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../popularity/data/repositories/sqlite_collection_repository.dart';
import '../../../popularity/domain/services/collection_service.dart';
import '../../../sales/data/repositories/sqlite_sales_repository.dart';
import '../../data/repositories/sqlite_finance_repository.dart';
import '../../domain/services/finance_service.dart';

final collectionRepositoryProvider = Provider<CollectionRepository>((ref) {
  return SqliteCollectionRepository(ref.watch(appDatabaseProvider));
});

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return SqliteSalesRepository(ref.watch(appDatabaseProvider));
});

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  return SqliteFinanceRepository(ref.watch(appDatabaseProvider));
});

final accountCollectionTotalsProvider =
    FutureProvider.family<CollectionTotals, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(collectionRepositoryProvider).getAccountTotals(accountId);
});

final accountCollectionHistoryProvider =
    FutureProvider.family<List<CollectionTransaction>, int>(
  (ref, accountId) async {
    ref.watch(dataRevisionProvider);
    return ref
        .watch(collectionRepositoryProvider)
        .listAccountTransactions(accountId);
  },
);

final allSalesProvider = FutureProvider<List<CardSaleRecord>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(salesRepositoryProvider).listSales();
});

final accountSalesProvider =
    FutureProvider.family<List<CardSaleRecord>, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(salesRepositoryProvider).listSales(accountId: accountId);
});

final overallFinanceSummaryProvider = FutureProvider<FinanceSummary>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getOverallSummary();
});

final accountFinanceSummaryProvider =
    FutureProvider.family<FinanceSummary, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getAccountSummary(accountId);
});

final financeByMobileProvider =
    FutureProvider<List<EntityFinanceBreakdown>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getBreakdownByMobile();
});

final financeByAccountProvider =
    FutureProvider<List<EntityFinanceBreakdown>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(financeRepositoryProvider).getBreakdownByAccount();
});

final financeTransactionsProvider =
    FutureProvider.family<List<FinanceTransactionRecord>, int?>(
  (ref, accountId) async {
    ref.watch(dataRevisionProvider);
    return ref
        .watch(financeRepositoryProvider)
        .listTransactions(accountId: accountId);
  },
);

class ReportRange {
  const ReportRange(this.from, this.to);
  final AppDate from;
  final AppDate to;

  @override
  bool operator ==(Object other) =>
      other is ReportRange && from == other.from && to == other.to;

  @override
  int get hashCode => Object.hash(from, to);
}

class PeriodReportData {
  const PeriodReportData({
    required this.finance,
    required this.collections,
    required this.byMobile,
  });

  final FinanceSummary finance;
  final CollectionTotals collections;
  final List<EntityFinanceBreakdown> byMobile;
}

final periodReportProvider =
    FutureProvider.family<PeriodReportData, ReportRange>((ref, range) async {
  ref.watch(dataRevisionProvider);
  final finRepo = ref.watch(financeRepositoryProvider);
  final colRepo = ref.watch(collectionRepositoryProvider);
  final finance = await finRepo.getOverallSummary(from: range.from, to: range.to);
  final collections =
      await colRepo.getTotalsInDateRange(from: range.from, to: range.to);
  final byMobile =
      await finRepo.getBreakdownByMobile(from: range.from, to: range.to);
  return PeriodReportData(
    finance: finance,
    collections: collections,
    byMobile: byMobile,
  );
});
