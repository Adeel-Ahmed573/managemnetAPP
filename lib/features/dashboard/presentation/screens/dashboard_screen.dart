import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../ultimate_spins/presentation/screens/spins_screen.dart';
import '../../data/repositories/sqlite_dashboard_repository.dart';

final dashboardSnapshotProvider = FutureProvider<DashboardSnapshot>((ref) async {
  ref.watch(dataRevisionProvider);
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
  return SqliteDashboardRepository(ref.watch(appDatabaseProvider))
      .loadSnapshot(settings: settings, today: AppDate.today());
});

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapAsync = ref.watch(dashboardSnapshotProvider);
    final currency = ref.watch(settingsProvider).value?.currency ?? 'PKR';

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
        ),
        title: const Text('PUBG Manager'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: snapAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading dashboard: $err')),
        data: (snap) {
          final statusColors = context.statusColors;
          final f = snap.finance;
          final c = snap.collections;

          return RefreshIndicator(
            onRefresh: () async {
              ref.read(dataRevisionProvider.notifier).bump();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // 1. Operations Overview
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        label: 'Accounts',
                        value: '${snap.totalAccounts}',
                        sublabel: '${snap.totalMobiles} mobiles',
                        icon: Icons.people_outline,
                        onTap: () => context.go(AppRoutes.accounts),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        label: 'Ready Spins',
                        value: '${snap.readyForSpinCount}',
                        sublabel: snap.missedSpinsCount > 0
                            ? '${snap.missedSpinsCount} missed'
                            : 'Due today',
                        icon: Icons.casino_outlined,
                        accent: snap.readyForSpinCount > 0
                            ? statusColors.ready
                            : null,
                        onTap: () => context.push(AppRoutes.spins),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        label: 'Reload Needed',
                        value: '${snap.reloadNeededCount}',
                        sublabel: 'UC cutoff reached',
                        icon: Icons.refresh_outlined,
                        accent: snap.reloadNeededCount > 0
                            ? statusColors.danger
                            : null,
                        onTap: () => context.go(AppRoutes.accounts),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _StatCard(
                        label: 'Events Active',
                        value:
                            '${snap.activeReturnCount} Ret · ${snap.purchaseGiftAvailableCount} Gift',
                        sublabel: 'Return & Purchase Gift',
                        icon: Icons.event_available_outlined,
                        accent: statusColors.returnActive,
                        onTap: () => context.go(AppRoutes.events),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 2. Finance KPIs
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.go(AppRoutes.finance),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.account_balance_wallet_outlined,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Finance Overview',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const Spacer(),
                              Chip(
                                label: Text('ROI ${f.roiDisplay}'),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _MiniMetric(
                                'Investment',
                                '$currency ${f.totalInvestment.toStringAsFixed(0)}',
                              ),
                              _MiniMetric(
                                'Income',
                                '$currency ${f.totalIncome.toStringAsFixed(0)}',
                              ),
                              _MiniMetric(
                                'Selling Bal',
                                '$currency ${f.sellingBalance.toStringAsFixed(0)}',
                              ),
                              _MiniMetric(
                                'Profit',
                                '$currency ${f.netProfit.toStringAsFixed(0)}',
                                color: f.netProfit >= 0
                                    ? statusColors.profitPositive
                                    : statusColors.profitNegative,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Collection Totals (all separate counters)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Collection Totals',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 14,
                          runSpacing: 10,
                          children: [
                            _MiniMetric(
                              'Mixed Pop',
                              PopularityParser.formatCompact(c.mixedPopularity),
                            ),
                            _MiniMetric(
                              'Cards',
                              PopularityParser.formatFull(c.popularityCards),
                            ),
                            _MiniMetric(
                              'Votes',
                              PopularityParser.formatFull(c.votes),
                            ),
                            _MiniMetric(
                              'Gems',
                              PopularityParser.formatFull(c.gems),
                            ),
                            _MiniMetric(
                              'Materials',
                              PopularityParser.formatFull(c.materials),
                            ),
                            _MiniMetric(
                              'Grenades',
                              PopularityParser.formatFull(c.grenades),
                            ),
                            _MiniMetric(
                              'Molotovs',
                              PopularityParser.formatFull(c.molotovs),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 4. Today's Priority Spins
                Row(
                  children: [
                    Text(
                      'Today\'s Spins',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => context.push(AppRoutes.spins),
                      child: const Text('View All'),
                    ),
                  ],
                ),
                if (snap.todaysSpins.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No spins due today.'),
                    ),
                  )
                else
                  for (final spin in snap.todaysSpins)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SpinTaskCard(spin: spin),
                    ),

                const SizedBox(height: 12),

                // 5. Upcoming / Active Events
                Row(
                  children: [
                    Text(
                      'Upcoming & Active Events',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.events),
                      child: const Text('Manage'),
                    ),
                  ],
                ),
                if (snap.upcomingEvents.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'No active or upcoming events configured. Add Purchase Gift or Ultimate dates in Events.',
                      ),
                    ),
                  )
                else
                  for (final ev in snap.upcomingEvents)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          ev.type == 'purchase_gift'
                              ? Icons.card_giftcard
                              : Icons.auto_awesome,
                          color: ev.type == 'purchase_gift'
                              ? statusColors.purchaseGift
                              : statusColors.warning,
                        ),
                        title: Text(
                          ev.type == 'purchase_gift'
                              ? 'Purchase Gift'
                              : 'Ultimate Event',
                        ),
                        subtitle: Text(
                          '${ev.startDate.formatDisplay()} → ${ev.endDate.formatDisplay()}',
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.sublabel,
    required this.icon,
    this.accent,
    this.onTap,
  });

  final String label;
  final String value;
  final String sublabel;
  final IconData icon;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? Theme.of(context).colorScheme.primary;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
              ),
              Text(
                sublabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
        ),
      ],
    );
  }
}
