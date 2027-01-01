import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/mobile_device.dart';
import '../providers/mobiles_provider.dart';

class MobilesScreen extends ConsumerWidget {
  const MobilesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summariesAsync = ref.watch(mobileSummariesProvider);
    final currency = ref.watch(
      settingsProvider.select((s) => s.value?.currency ?? 'PKR'),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
        ),
        title: const Text('Mobiles'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_mobiles',
        onPressed: () => _showAddMobileDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add Mobile'),
      ),
      body: summariesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading mobiles: $err')),
        data: (summaries) {
          if (summaries.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.smartphone_outlined,
                      size: 56,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No mobiles added yet',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Add your first mobile to start organizing PUBG accounts '
                      'in entry order.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _showAddMobileDialog(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('Add First Mobile'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: summaries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final summary = summaries[index];
              return _MobileSummaryCard(
                summary: summary,
                currency: currency,
                allMobiles: summaries.map((s) => s.mobile).toList(),
                onTap: () => context.push('/mobiles/${summary.mobile.id}'),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showAddMobileDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Mobile'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Mobile Name',
            hintText: 'e.g. Mobile 1, Redmi Note 12',
          ),
          onSubmitted: (val) {
            if (val.trim().isNotEmpty) Navigator.pop(ctx, val.trim());
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = controller.text.trim();
              if (name.isNotEmpty) Navigator.pop(ctx, name);
            },
            child: const Text('Add & Enter Accounts'),
          ),
        ],
      ),
    );
    disposeControllersLater([controller]);

    if (createdName == null || !context.mounted) return;
    final mobile =
        await ref.read(mobileRepositoryProvider).createMobile(createdName);
    ref.read(dataRevisionProvider.notifier).bump();

    // Section 6: After adding a mobile, the account-entry page opens.
    if (context.mounted) {
      context.push('/accounts/new?mobileId=${mobile.id}');
    }
  }
}

class _MobileSummaryCard extends ConsumerWidget {
  const _MobileSummaryCard({
    required this.summary,
    required this.currency,
    required this.allMobiles,
    required this.onTap,
  });

  final MobileSummary summary;
  final String currency;
  final List<MobileDevice> allMobiles;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusColors = context.statusColors;
    final mobile = summary.mobile;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    child: Text(
                      '${mobile.mobileIndex}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mobile.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${summary.accountCount} account${summary.accountCount == 1 ? '' : 's'} · '
                          '30+: ${summary.level30Count}  40+: ${summary.level40Count}  50+: ${summary.level50Count}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (summary.readySpinsCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColors.ready.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${summary.readySpinsCount} spins',
                        style: TextStyle(
                          color: statusColors.ready,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'rename') {
                        _renameMobile(context, ref, mobile);
                      } else if (action == 'add_account') {
                        context.push('/accounts/new?mobileId=${mobile.id}');
                      } else if (action == 'bulk_add') {
                        context.push('/accounts/bulk?mobileId=${mobile.id}');
                      } else if (action == 'delete') {
                        _deleteMobile(context, ref, summary, allMobiles);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'add_account',
                        child: Text('Add Account'),
                      ),
                      PopupMenuItem(
                        value: 'bulk_add',
                        child: Text('Bulk Add Accounts'),
                      ),
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MiniStatChip(
                    label: 'Pop',
                    value: PopularityParser.formatCompact(summary.totalMixedPop),
                  ),
                  _MiniStatChip(label: 'Cards', value: '${summary.totalCards}'),
                  _MiniStatChip(label: 'Votes', value: '${summary.totalVotes}'),
                  _MiniStatChip(label: 'Gems', value: '${summary.totalGems}'),
                  _MiniStatChip(
                    label: 'Net',
                    value:
                        '$currency ${summary.netProfit.toStringAsFixed(0)}',
                    valueColor: summary.netProfit >= 0
                        ? statusColors.profitPositive
                        : statusColors.profitNegative,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _renameMobile(
    BuildContext context,
    WidgetRef ref,
    MobileDevice mobile,
  ) async {
    final controller = TextEditingController(text: mobile.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Mobile'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'New Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    disposeControllersLater([controller]);
    if (nextName == null) return;
    await ref.read(mobileRepositoryProvider).renameMobile(mobile.id, nextName);
    ref.read(dataRevisionProvider.notifier).bump();
  }

  Future<void> _deleteMobile(
    BuildContext context,
    WidgetRef ref,
    MobileSummary summary,
    List<MobileDevice> allMobiles,
  ) async {
    final otherMobiles =
        allMobiles.where((m) => m.id != summary.mobile.id).toList();
    int? moveTargetId = otherMobiles.isNotEmpty ? otherMobiles.first.id : null;
    bool deleteAccounts = otherMobiles.isEmpty;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Delete "${summary.mobile.name}"?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (summary.accountCount == 0)
                const Text('This mobile has no accounts and can be deleted safely.')
              else ...[
                Text(
                  'This mobile has ${summary.accountCount} account(s). Choose what to do with them:',
                ),
                const SizedBox(height: 12),
                if (otherMobiles.isNotEmpty)
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Move')),
                      ButtonSegment(value: true, label: Text('Delete All')),
                    ],
                    selected: {deleteAccounts},
                    onSelectionChanged: (sel) =>
                        setState(() => deleteAccounts = sel.first),
                  ),
                const SizedBox(height: 12),
                if (!deleteAccounts && otherMobiles.isNotEmpty)
                  DropdownButtonFormField<int>(
                    initialValue: moveTargetId,
                    items: [
                      for (final m in otherMobiles)
                        DropdownMenuItem(value: m.id, child: Text(m.name)),
                    ],
                    onChanged: (v) => setState(() => moveTargetId = v),
                    decoration:
                        const InputDecoration(labelText: 'Destination Mobile'),
                  )
                else
                  Text(
                    'All ${summary.accountCount} account(s) in this mobile will be permanently deleted.',
                    style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                  ),
              ],
            ],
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
      ),
    );

    if (confirmed != true) return;
    await ref.read(mobileRepositoryProvider).deleteMobile(
          summary.mobile.id,
          moveAccountsToMobileId:
              (!deleteAccounts && summary.accountCount > 0) ? moveTargetId : null,
          deleteOwnedAccounts: deleteAccounts,
        );
    ref.read(dataRevisionProvider.notifier).bump();
  }
}

class _MiniStatChip extends StatelessWidget {
  const _MiniStatChip({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodySmall,
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: valueColor ?? scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
