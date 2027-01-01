import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../accounts/domain/entities/account.dart';
import '../../../accounts/presentation/providers/accounts_provider.dart';
import '../../../accounts/presentation/widgets/account_filter_sheet.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../uc_management/domain/services/uc_age_service.dart';
import '../../domain/entities/mobile_device.dart';
import '../providers/mobiles_provider.dart';

class MobileDetailScreen extends ConsumerStatefulWidget {
  const MobileDetailScreen({super.key, required this.mobileId});

  final int mobileId;

  @override
  ConsumerState<MobileDetailScreen> createState() => _MobileDetailScreenState();
}

class _MobileDetailScreenState extends ConsumerState<MobileDetailScreen> {
  AccountFilter _filter = const AccountFilter();
  bool _reorderMode = false;

  @override
  void initState() {
    super.initState();
    _filter = AccountFilter(mobileId: widget.mobileId);
  }

  @override
  Widget build(BuildContext context) {
    final summariesAsync = ref.watch(mobileSummariesProvider);
    final accountsAsync = ref.watch(mobileAccountsProvider(_filter));
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();
    final today = AppDate.today();
    const ucAgeService = UcAgeService();

    final summary = summariesAsync.value?.cast<MobileSummary?>().firstWhere(
          (s) => s?.mobile.id == widget.mobileId,
          orElse: () => null,
        );
    final allMobiles =
        summariesAsync.value?.map((s) => s.mobile).toList() ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(summary?.mobile.name ?? 'Mobile'),
        actions: [
          if (_filter.sortBy == AccountSortOption.entryOrder &&
              !_filter.hasActiveFilters)
            IconButton(
              tooltip: _reorderMode ? 'Finish Reordering' : 'Drag to Reorder',
              icon: Icon(_reorderMode ? Icons.check : Icons.reorder),
              onPressed: () => setState(() => _reorderMode = !_reorderMode),
            ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'bulk') {
                context.push('/accounts/bulk?mobileId=${widget.mobileId}');
              } else if (value == 'csv') {
                context.push('/import-export?mobileId=${widget.mobileId}');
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
        heroTag: 'fab_mobile_detail_${widget.mobileId}',
        onPressed: () =>
            context.push('/accounts/new?mobileId=${widget.mobileId}'),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Account'),
      ),
      body: Column(
        children: [
          if (summary != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _MetricCol('Accounts', '${summary.accountCount}'),
                      _MetricCol(
                        'Pop',
                        PopularityParser.formatCompact(summary.totalMixedPop),
                      ),
                      _MetricCol('Cards', '${summary.totalCards}'),
                      _MetricCol('Gems', '${summary.totalGems}'),
                      _MetricCol(
                        'Net',
                        '${settings.currency} ${summary.netProfit.toStringAsFixed(0)}',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (!_reorderMode)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search name, number, or UID...',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense: true,
                      ),
                      onChanged: (val) {
                        setState(() {
                          _filter = _filter.copyWith(
                            searchQuery: val.trim().isEmpty ? null : val.trim(),
                            clearSearchQuery: val.trim().isEmpty,
                          );
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Filter & Sort',
                    icon: Badge(
                      isLabelVisible: _filter.hasActiveFilters,
                      child: const Icon(Icons.filter_list),
                    ),
                    onPressed: () async {
                      final next = await showAccountFilterSheet(
                        context,
                        current: _filter,
                      );
                      if (next != null) {
                        setState(() => _filter = next);
                      }
                    },
                  ),
                  PopupMenuButton<AccountSortOption>(
                    tooltip: 'Sort accounts',
                    icon: const Icon(Icons.sort),
                    initialValue: _filter.sortBy,
                    onSelected: (sort) =>
                        setState(() => _filter = _filter.copyWith(sortBy: sort)),
                    itemBuilder: (_) => [
                      for (final opt in AccountSortOption.values)
                        PopupMenuItem(value: opt, child: Text(opt.label)),
                    ],
                  ),
                ],
              ),
            ),
          if (_reorderMode)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.primaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Drag handles to reorder accounts in entry order.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          Expanded(
            child: accountsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (items) {
                if (items.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No accounts in this mobile yet.'),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => context.push(
                            '/accounts/new?mobileId=${widget.mobileId}',
                          ),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Account'),
                        ),
                      ],
                    ),
                  );
                }

                if (_reorderMode) {
                  return ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: items.length,
                    onReorderItem: (oldIndex, newIndex) async {
                      final mutable = List<AccountListItem>.from(items);
                      final moved = mutable.removeAt(oldIndex);
                      mutable.insert(newIndex, moved);
                      await ref
                          .read(accountRepositoryProvider)
                          .reorderAccountsInMobile(
                            widget.mobileId,
                            mutable.map((e) => e.account.id).toList(),
                          );
                      ref.read(dataRevisionProvider.notifier).bump();
                    },
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        key: ValueKey(item.account.id),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Text('#${index + 1}'),
                          title: Text(item.account.nickname),
                          subtitle: Text(
                            item.account.pubgUid ?? item.account.category,
                          ),
                          trailing: ReorderableDragStartListener(
                            index: index,
                            child: const Icon(Icons.drag_handle),
                          ),
                        ),
                      );
                    },
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final ucEval = ucAgeService.evaluate(
                      purchaseDate: item.activePurchaseDate,
                      today: today,
                      settings: settings,
                    );
                    return _AccountListCard(
                      index: index + 1,
                      item: item,
                      ucEval: ucEval,
                      allMobiles: allMobiles,
                      onOpen: () => context.push('/accounts/${item.account.id}'),
                      onEdit: () =>
                          context.push('/accounts/${item.account.id}/edit'),
                      onMove: (targetMobileId) async {
                        await ref
                            .read(accountRepositoryProvider)
                            .moveAccountToMobile(
                              item.account.id,
                              targetMobileId,
                            );
                        ref.read(dataRevisionProvider.notifier).bump();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Account moved — all history preserved.',
                              ),
                            ),
                          );
                        }
                      },
                      onDelete: () => _confirmDeleteAccount(
                        context,
                        item.account,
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

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    Account account,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${account.nickname}"?'),
        content: const Text(
          'This removes the account and its cycles, spins, collections, and sales.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(accountRepositoryProvider).deleteAccount(account.id);
      ref.read(dataRevisionProvider.notifier).bump();
    }
  }
}

class _MetricCol extends StatelessWidget {
  const _MetricCol(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _AccountListCard extends StatelessWidget {
  const _AccountListCard({
    required this.index,
    required this.item,
    required this.ucEval,
    required this.allMobiles,
    required this.onOpen,
    required this.onEdit,
    required this.onMove,
    required this.onDelete,
  });

  final int index;
  final AccountListItem item;
  final UcAgeSummary ucEval;
  final List<MobileDevice> allMobiles;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final ValueChanged<int> onMove;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final statusColors = context.statusColors;
    final acc = item.account;

    final String ucLabel;
    final Color ucColor;
    if (ucEval.ageDays == null) {
      ucLabel = 'UC: Not configured';
      ucColor = statusColors.muted;
    } else if (ucEval.reloadRequired) {
      ucLabel = 'Age ${ucEval.ageDays}d · Reload';
      ucColor = statusColors.danger;
    } else {
      ucLabel = 'UC Age ${ucEval.ageDays}d';
      ucColor = ucEval.stage == UcAgeStage.round2Active
          ? statusColors.ready
          : statusColors.warning;
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '#$index',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    acc.nickname,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: ucColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    ucLabel,
                    style: TextStyle(
                      color: ucColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) async {
                    if (action == 'edit') {
                      onEdit();
                    } else if (action == 'move') {
                      final others =
                          allMobiles.where((m) => m.id != acc.mobileId).toList();
                      if (others.isEmpty) return;
                      final chosen = await showDialog<int>(
                        context: context,
                        builder: (ctx) => SimpleDialog(
                          title: const Text('Move to Mobile'),
                          children: [
                            for (final m in others)
                              SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, m.id),
                                child: Text(m.name),
                              ),
                          ],
                        ),
                      );
                      if (chosen != null) onMove(chosen);
                    } else if (action == 'delete') {
                      onDelete();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    if (allMobiles.length > 1)
                      const PopupMenuItem(
                        value: 'move',
                        child: Text('Move to Another Mobile'),
                      ),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (acc.accountNumber != null) '#${acc.accountNumber}',
                if (acc.pubgUid != null) 'UID: ${acc.pubgUid}',
                if (acc.level != null) 'Lv ${acc.level}',
                acc.category,
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                Text(
                  'Pop: ${PopularityParser.formatCompact(item.mixedPop)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'Cards: ${item.cards}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'Votes: ${item.votes}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  'Gems: ${item.gems}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}
