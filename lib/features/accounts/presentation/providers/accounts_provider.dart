import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/repositories/sqlite_account_repository.dart';
import '../../domain/entities/account.dart';
import '../../domain/repositories/account_repository.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return SqliteAccountRepository(ref.watch(appDatabaseProvider));
});

class AccountFilterNotifier extends Notifier<AccountFilter> {
  @override
  AccountFilter build() => const AccountFilter();

  void update(AccountFilter filter) => state = filter;

  void setSearch(String query) {
    state = state.copyWith(
      searchQuery: query.trim().isEmpty ? null : query.trim(),
      clearSearchQuery: query.trim().isEmpty,
    );
  }

  void clearAll() {
    state = AccountFilter(mobileId: state.mobileId);
  }
}

final globalAccountFilterProvider =
    NotifierProvider<AccountFilterNotifier, AccountFilter>(
  AccountFilterNotifier.new,
);

class PagedAccountsState {
  const PagedAccountsState({
    required this.items,
    required this.totalCount,
    required this.hasMore,
    this.isLoadingMore = false,
  });

  final List<AccountListItem> items;
  final int totalCount;
  final bool hasMore;
  final bool isLoadingMore;

  PagedAccountsState copyWith({
    List<AccountListItem>? items,
    int? totalCount,
    bool? hasMore,
    bool? isLoadingMore,
  }) {
    return PagedAccountsState(
      items: items ?? this.items,
      totalCount: totalCount ?? this.totalCount,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }
}

class PagedAccountsNotifier extends AsyncNotifier<PagedAccountsState> {
  static const int pageSize = 50;

  @override
  Future<PagedAccountsState> build() async {
    ref.watch(dataRevisionProvider);
    final filter = ref.watch(globalAccountFilterProvider);
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();
    final repo = ref.watch(accountRepositoryProvider);
    final todayIso = AppDate.today().toIso();

    final total = await repo.countAccounts(
      filter: filter,
      settings: settings,
      todayIso: todayIso,
    );
    final items = await repo.queryAccounts(
      filter: filter,
      settings: settings,
      todayIso: todayIso,
      limit: pageSize,
      offset: 0,
    );

    return PagedAccountsState(
      items: items,
      totalCount: total,
      hasMore: items.length < total,
    );
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));
    final filter = ref.read(globalAccountFilterProvider);
    final settings =
        ref.read(settingsProvider).value ?? AppSettings.defaults();
    final repo = ref.read(accountRepositoryProvider);
    final todayIso = AppDate.today().toIso();

    final nextPage = await repo.queryAccounts(
      filter: filter,
      settings: settings,
      todayIso: todayIso,
      limit: pageSize,
      offset: current.items.length,
    );

    final merged = [...current.items, ...nextPage];
    state = AsyncData(
      PagedAccountsState(
        items: merged,
        totalCount: current.totalCount,
        hasMore: merged.length < current.totalCount,
        isLoadingMore: false,
      ),
    );
  }
}

final pagedAccountsProvider =
    AsyncNotifierProvider<PagedAccountsNotifier, PagedAccountsState>(
  PagedAccountsNotifier.new,
);

/// Loads all accounts for a single mobile in entry order (supports drag-to-reorder
/// and mobile-scoped filtering).
final mobileAccountsProvider =
    FutureProvider.family<List<AccountListItem>, AccountFilter>(
  (ref, filter) async {
    ref.watch(dataRevisionProvider);
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();
    final repo = ref.watch(accountRepositoryProvider);
    return repo.queryAccounts(
      filter: filter,
      settings: settings,
      todayIso: AppDate.today().toIso(),
      limit: 1000,
      offset: 0,
    );
  },
);
