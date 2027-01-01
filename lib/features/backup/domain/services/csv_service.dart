import 'dart:io';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../accounts/data/repositories/sqlite_account_repository.dart';
import '../../../finance/data/repositories/sqlite_finance_repository.dart';
import '../../../settings/domain/entities/app_settings.dart';

/// Pure CSV export generator for Accounts, Finance ledger, and Collection reports (Section 8).
class CsvService {
  const CsvService();

  Future<String> buildAccountsCsv(
    AppDatabase database,
    AppSettings settings,
  ) async {
    final repo = SqliteAccountRepository(database);
    final items = await repo.queryAccounts(
      settings: settings,
      todayIso: AppDate.today().toIso(),
      limit: 5000,
    );

    final rows = <List<dynamic>>[
      [
        'mobile',
        'nickname',
        'account_number',
        'pubg_uid',
        'level',
        'category',
        'status',
        'current_uc',
        'purchase_date',
        'mixed_popularity',
        'cards',
        'votes',
        'gems',
        'materials',
        'grenades',
        'molotovs',
        'notes',
      ],
      for (final item in items)
        [
          item.mobileName,
          item.account.nickname,
          item.account.accountNumber ?? '',
          item.account.pubgUid ?? '',
          item.account.level?.toString() ?? '',
          item.account.category,
          item.account.status,
          item.activeUcTotal?.toString() ?? '',
          item.activePurchaseDate?.toIso() ?? '',
          item.mixedPop,
          item.cards,
          item.votes,
          item.gems,
          item.materials,
          item.grenades,
          item.molotovs,
          item.account.notes ?? '',
        ],
    ];

    return csv.encode(rows);
  }

  Future<String> buildFinanceCsv(AppDatabase database) async {
    final repo = SqliteFinanceRepository(database);
    final txs = await repo.listTransactions(limit: 10000);

    final rows = <List<dynamic>>[
      [
        'date',
        'direction',
        'category',
        'account',
        'mobile',
        'amount',
        'payment_method',
        'note',
      ],
      for (final tx in txs)
        [
          tx.date.toIso(),
          tx.direction,
          tx.category,
          tx.accountNickname ?? 'General',
          tx.mobileName ?? '',
          tx.amount.toStringAsFixed(2),
          tx.paymentMethod ?? '',
          tx.note ?? '',
        ],
    ];

    return csv.encode(rows);
  }

  Future<String> buildCollectionsReportCsv(
    AppDatabase database,
    AppSettings settings,
  ) async {
    final repo = SqliteAccountRepository(database);
    final items = await repo.queryAccounts(
      settings: settings,
      todayIso: AppDate.today().toIso(),
      limit: 5000,
    );

    final rows = <List<dynamic>>[
      [
        'mobile',
        'nickname',
        'pubg_uid',
        'mixed_popularity',
        'popularity_cards',
        'card_pop_value',
        'votes',
        'gems',
        'materials',
        'grenades',
        'molotovs',
      ],
      for (final item in items)
        [
          item.mobileName,
          item.account.nickname,
          item.account.pubgUid ?? '',
          item.mixedPop,
          item.cards,
          item.cards * settings.cardPopularityValue,
          item.votes,
          item.gems,
          item.materials,
          item.grenades,
          item.molotovs,
        ],
    ];

    return csv.encode(rows);
  }

  Future<File> writeCsvToFile(String fileName, String csvContent) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    return file.writeAsString(csvContent);
  }
}
