import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../uc_management/domain/services/uc_age_service.dart';
import '../../domain/entities/account.dart';
import '../providers/accounts_provider.dart';
import '../widgets/account_filter_sheet.dart';

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 250) {
      ref.read(pagedAccountsProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pagedAsync = ref.watch(pagedAccountsProvider);
    final filter = ref.watch(globalAccountFilterProvider);
    final mobilesAsync = ref.watch(mobilesListProvider);
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();
    final today = AppDate.today();
    const ucAgeService = UcAgeService();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
        ),
        title: pagedAsync.whenOrNull(
              data: (state) => Text('Accounts (${state.totalCount})'),
            ) ??
            const Text('Accounts'),
        actions: [
          IconButton(
            tooltip: 'Filter & Sort',
            icon: Badge(
              isLabelVisible: filter.hasActiveFilters,
              child: const Icon(Icons.filter_list),
            ),
            onPressed: () async {
              final next = await showAccountFilterSheet(
                context,
                current: filter,
              );
              if (next != null) {
                ref.read(globalAccountFilterProvider.notifier).update(next);
              }
            },
          ),
          PopupMenuButton<AccountSortOption>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: filter.sortBy,
            onSelected: (sort) => ref
                .read(globalAccountFilterProvider.notifier)
                .update(filter.copyWith(sortBy: sort)),
            itemBuilder: (_) => [
              for (final opt in AccountSortOption.values)
                PopupMenuItem(value: opt, child: Text(opt.label)),
            ],
          ),
          PopupMenuButton<String>(
            onSelected: (action) {
              if (action == 'bulk') {
                context.push('/accounts/bulk');
              } else if (action == 'csv') {
                context.push('/import-export');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'bulk', child: Text('Bulk Add Accounts')),
              PopupMenuItem(value: 'csv', child: Text('Import CSV')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_accounts',
        onPressed: () {
          final mobiles = mobilesAsync.value ?? const [];
          if (mobiles.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Add a Mobile first from the Mobiles tab.'),
              ),
            );
            return;
          }
          context.push('/accounts/new');
        },
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Account'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search name, number, UID, or mobile...',
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                suffixIcon: (filter.searchQuery?.isNotEmpty ?? false)
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => ref
                            .read(globalAccountFilterProvider.notifier)
                            .setSearch(''),
                      )
                    : null,
              ),
              onChanged: (q) =>
                  ref.read(globalAccountFilterProvider.notifier).setSearch(q),
            ),
          ),
          Expanded(
            child: pagedAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (state) {
                if (state.items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.people_outline,
                            size: 54,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            filter.searchQuery != null ||
                                    filter.hasActiveFilters
                                ? 'No matching accounts'
                                : 'No accounts yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add accounts one at a time, via Bulk Add, or CSV import.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                  itemCount: state.items.length + (state.hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= state.items.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final item = state.items[index];
                    final ucEval = ucAgeService.evaluate(
                      purchaseDate: item.activePurchaseDate,
                      today: today,
                      settings: settings,
                    );
                    final statusColors = context.statusColors;

                    final String ucBadge;
                    final Color ucColor;
                    if (ucEval.ageDays == null) {
                      ucBadge = 'No UC';
                      ucColor = statusColors.muted;
                    } else if (ucEval.reloadRequired) {
                      ucBadge = '${ucEval.ageDays}d · Reload';
                      ucColor = statusColors.danger;
                    } else {
                      ucBadge = '${ucEval.ageDays}d';
                      ucColor = ucEval.stage == UcAgeStage.round2Active
                          ? statusColors.ready
                          : statusColors.warning;
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        onTap: () => context.push('/accounts/${item.account.id}'),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.account.nickname,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ucColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                ucBadge,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ucColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                [
                                  item.mobileName,
                                  if (item.account.accountNumber != null)
                                    '#${item.account.accountNumber}',
                                  if (item.account.pubgUid != null)
                                    'UID ${item.account.pubgUid}',
                                  item.account.category,
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Pop ${PopularityParser.formatCompact(item.mixedPop)} · '
                                'Cards ${item.cards} · Votes ${item.votes} · Gems ${item.gems}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
