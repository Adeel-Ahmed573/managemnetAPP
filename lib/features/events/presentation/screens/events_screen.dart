import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../uc_management/domain/services/purchase_priority_service.dart';
import '../../../uc_management/presentation/widgets/uc_purchase_sheet.dart';
import '../../domain/entities/event_models.dart';
import '../../domain/services/purchase_gift_service.dart';
import '../../domain/services/return_event_service.dart';
import '../../domain/services/ultimate_event_service.dart';
import '../providers/events_provider.dart';

class EventsScreen extends ConsumerWidget {
  const EventsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
          ),
          title: const Text('Events'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Calendar'),
              Tab(text: 'Return Tracker'),
              Tab(text: 'Buy UC Priority'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _EventCalendarTab(),
            _ReturnTrackerTab(),
            _PurchasePriorityTab(),
          ],
        ),
      ),
    );
  }
}

class _EventCalendarTab extends ConsumerStatefulWidget {
  const _EventCalendarTab();

  @override
  ConsumerState<_EventCalendarTab> createState() => _EventCalendarTabState();
}

class _EventCalendarTabState extends ConsumerState<_EventCalendarTab> {
  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    final today = AppDate.today();
    _year = today.year;
    _month = today.month;
  }

  void _shiftMonth(int delta) {
    final total = (_year * 12 + (_month - 1)) + delta;
    setState(() {
      _year = total ~/ 12;
      _month = (total % 12) + 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final defsAsync = ref.watch(eventDefinitionsProvider);
    final statusColors = context.statusColors;

    return defsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (defs) {
        final giftEvents =
            defs.where((d) => d.type == 'purchase_gift').toList();
        final ultimateEvents =
            defs.where((d) => d.type == 'ultimate').toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        _showEventEditor(context, ref, type: 'purchase_gift'),
                    icon: const Icon(Icons.card_giftcard_outlined, size: 18),
                    label: const Text('Add Purchase Gift'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () =>
                        _showEventEditor(context, ref, type: 'ultimate'),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: const Text('Add Ultimate'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => _shiftMonth(-1),
                        ),
                        Text(
                          '${_monthName(_month)} $_year',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => _shiftMonth(1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _MonthGrid(
                      year: _year,
                      month: _month,
                      giftEvents: giftEvents,
                      ultimateEvents: ultimateEvents,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _LegendDot(
                          color: statusColors.purchaseGift,
                          label: 'Purchase Gift',
                        ),
                        const SizedBox(width: 16),
                        _LegendDot(
                          color: statusColors.warning,
                          label: 'Ultimate Event',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Configured Events (${defs.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            if (defs.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No Purchase Gift or Ultimate events configured yet. '
                    'Add event dates manually above (prefills are only suggestions).',
                  ),
                ),
              )
            else
              for (final def in defs)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: (def.type == 'purchase_gift'
                              ? statusColors.purchaseGift
                              : statusColors.warning)
                          .withValues(alpha: 0.18),
                      child: Icon(
                        def.type == 'purchase_gift'
                            ? Icons.card_giftcard
                            : Icons.auto_awesome,
                        color: def.type == 'purchase_gift'
                            ? statusColors.purchaseGift
                            : statusColors.warning,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      def.type == 'purchase_gift'
                          ? 'Purchase Gift'
                          : 'Ultimate Event',
                    ),
                    subtitle: Text(
                      '${def.startDate.formatDisplay()} → ${def.endDate.formatDisplay()}'
                      '${def.note == null ? '' : '\n${def.note}'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => _showEventEditor(
                            context,
                            ref,
                            type: def.type,
                            existing: def,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () async {
                            await ref
                                .read(eventRepositoryProvider)
                                .deleteEventDefinition(def.id);
                            ref.read(dataRevisionProvider.notifier).bump();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }

  Future<void> _showEventEditor(
    BuildContext context,
    WidgetRef ref, {
    required String type,
    EventDefinition? existing,
  }) async {
    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults();
    final today = AppDate.today();

    AppDate startDate;
    AppDate endDate;
    if (existing != null) {
      startDate = existing.startDate;
      endDate = existing.endDate;
    } else if (type == 'ultimate') {
      final prefill =
          const UltimateEventService().suggestDefaultWindow(_year, _month, settings);
      startDate = prefill.startDate;
      endDate = prefill.endDate;
    } else {
      final prefill = const PurchaseGiftService().suggestEndOfMonthPrefill(today);
      startDate = prefill.startDate;
      endDate = prefill.endDate;
    }
    final noteCtrl = TextEditingController(text: existing?.note ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            '${existing == null ? 'Add' : 'Edit'} '
            '${type == 'purchase_gift' ? 'Purchase Gift' : 'Ultimate Event'}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start Date'),
                subtitle: Text(startDate.formatDisplay()),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final p = await showDatePicker(
                    context: ctx,
                    initialDate: startDate.toDateTime(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (p != null) {
                    setDialogState(() => startDate = AppDate.fromDateTime(p));
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('End Date'),
                subtitle: Text(endDate.formatDisplay()),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final p = await showDatePicker(
                    context: ctx,
                    initialDate: endDate.toDateTime(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (p != null) {
                    setDialogState(() => endDate = AppDate.fromDateTime(p));
                  }
                },
              ),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (Optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (endDate.isBefore(startDate)) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('End date must be on or after start date.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final repo = ref.read(eventRepositoryProvider);
      if (existing == null) {
        await repo.createEventDefinition(
          type: type,
          startDate: startDate,
          endDate: endDate,
          note: noteCtrl.text.trim(),
        );
      } else {
        await repo.updateEventDefinition(
          EventDefinition(
            id: existing.id,
            type: existing.type,
            startDate: startDate,
            endDate: endDate,
            note: noteCtrl.text.trim(),
            createdAt: existing.createdAt,
          ),
        );
      }
      ref.read(dataRevisionProvider.notifier).bump();
    }
    disposeControllersLater([noteCtrl]);
  }

  static String _monthName(int m) => const [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December',
      ][m - 1];
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.year,
    required this.month,
    required this.giftEvents,
    required this.ultimateEvents,
  });

  final int year;
  final int month;
  final List<EventDefinition> giftEvents;
  final List<EventDefinition> ultimateEvents;

  @override
  Widget build(BuildContext context) {
    final daysCount = AppDate.daysInMonth(year, month);
    final firstWeekday = DateTime(year, month, 1).weekday; // 1=Mon .. 7=Sun
    final leadingBlanks = firstWeekday - 1;
    final today = AppDate.today();
    final statusColors = context.statusColors;

    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(
                  child: Text(d, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent: 38,
          ),
          itemCount: leadingBlanks + daysCount,
          itemBuilder: (context, idx) {
            if (idx < leadingBlanks) return const SizedBox.shrink();
            final dayNum = idx - leadingBlanks + 1;
            final date = AppDate(year, month, dayNum);
            final inGift = giftEvents.any(
              (e) => date.isOnOrAfter(e.startDate) && date.isOnOrBefore(e.endDate),
            );
            final inUlt = ultimateEvents.any(
              (e) => date.isOnOrAfter(e.startDate) && date.isOnOrBefore(e.endDate),
            );
            final isToday = date == today;

            return Container(
              margin: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: isToday
                    ? Border.all(
                        color: Theme.of(context).colorScheme.primary,
                        width: 1.5,
                      )
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('$dayNum', style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (inGift)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: statusColors.purchaseGift,
                            shape: BoxShape.circle,
                          ),
                        ),
                      if (inUlt)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: statusColors.warning,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _ReturnTrackerTab extends ConsumerWidget {
  const _ReturnTrackerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(returnTrackersProvider);
    final statusColors = context.statusColors;

    return trackersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (trackers) {
        if (trackers.isEmpty) {
          return const Center(
            child: Text('Add accounts to track Return events.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: trackers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final item = trackers[index];
            final eval = item.evaluation;
            final (badgeText, badgeColor) = switch (eval.status) {
              ReturnEventStatus.notConfigured => (
                  'Not configured',
                  statusColors.muted
                ),
              ReturnEventStatus.waitingInactive => (
                  'In ${eval.daysUntilWorkingActivation ?? '?'}d (working)',
                  statusColors.warning
                ),
              ReturnEventStatus.eligibleInGame => (
                  'In-game ready (buffer 1d)',
                  statusColors.warning
                ),
              ReturnEventStatus.readyToActivate => (
                  'Ready to activate',
                  statusColors.ready
                ),
              ReturnEventStatus.active => (
                  'Active · ${eval.daysRemainingActive}d left',
                  statusColors.returnActive
                ),
              ReturnEventStatus.expiringSoon => (
                  'Expiring · ${eval.daysRemainingActive}d left',
                  statusColors.danger
                ),
              ReturnEventStatus.expired => ('Expired', statusColors.muted),
            };

            return Card(
              child: ListTile(
                title: Text(item.accountNickname),
                subtitle: Text(
                  '${item.mobileName} · Last active: '
                  '${item.record?.lastActiveDate?.formatDisplay() ?? 'Not configured'}'
                  '${eval.expiryDate.isConfigured ? '\nExpires: ${eval.expiryDate.displayText}' : ''}',
                ),
                trailing: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                onTap: () => _editReturnRecord(context, ref, item),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _editReturnRecord(
    BuildContext context,
    WidgetRef ref,
    ReturnTrackerItem item,
  ) async {
    AppDate? lastActive = item.record?.lastActiveDate;
    AppDate? actualActivation = item.record?.activationDate;
    AppDate? actualExpiry = item.record?.expiryDate;
    final reasonCtrl =
        TextEditingController(text: item.record?.overrideReason ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Return Event · ${item.accountNickname}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _DatePickTile(
                  label: 'Last Active Date (Day 0)',
                  date: lastActive,
                  onPick: (d) => setState(() => lastActive = d),
                  onClear: () => setState(() => lastActive = null),
                ),
                _DatePickTile(
                  label: 'Actual Activation Date (Override)',
                  date: actualActivation,
                  onPick: (d) => setState(() => actualActivation = d),
                  onClear: () => setState(() => actualActivation = null),
                ),
                _DatePickTile(
                  label: 'Actual Expiry Date (Override)',
                  date: actualExpiry,
                  onPick: (d) => setState(() => actualExpiry = d),
                  onClear: () => setState(() => actualExpiry = null),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Override Reason (Optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final settings =
          ref.read(settingsProvider).value ?? AppSettings.defaults();
      await ref.read(eventRepositoryProvider).saveReturnRecord(
            accountId: item.accountId,
            settings: settings,
            today: AppDate.today(),
            lastActiveDate: lastActive,
            actualActivationDate: actualActivation,
            actualExpiryDate: actualExpiry,
            overrideReason: reasonCtrl.text.trim(),
          );
      ref.read(dataRevisionProvider.notifier).bump();
    }
    disposeControllersLater([reasonCtrl]);
  }
}

class _DatePickTile extends StatelessWidget {
  const _DatePickTile({
    required this.label,
    required this.date,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final AppDate? date;
  final ValueChanged<AppDate> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label),
      subtitle: Text(date?.formatDisplay() ?? 'Not configured'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (date != null)
            IconButton(
              icon: const Icon(Icons.clear, size: 18),
              onPressed: onClear,
            ),
          const Icon(Icons.calendar_today_outlined, size: 18),
        ],
      ),
      onTap: () async {
        final p = await showDatePicker(
          context: context,
          initialDate: date?.toDateTime() ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2035),
        );
        if (p != null) onPick(AppDate.fromDateTime(p));
      },
    );
  }
}

class _PurchasePriorityTab extends ConsumerWidget {
  const _PurchasePriorityTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prioritiesAsync = ref.watch(purchasePrioritiesProvider);
    final defsAsync = ref.watch(eventDefinitionsProvider);
    final statusColors = context.statusColors;
    final today = AppDate.today();

    final activeGift = defsAsync.value?.cast<EventDefinition?>().firstWhere(
          (d) =>
              d != null &&
              d.type == 'purchase_gift' &&
              today.isOnOrAfter(d.startDate) &&
              today.isOnOrBefore(d.endDate),
          orElse: () => null,
        );

    return prioritiesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Text('Add accounts to see UC purchase priorities.'),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final item = items[index];
            final color = switch (item.priority.status) {
              PurchasePriorityStatus.purchaseUcNow => statusColors.ready,
              PurchasePriorityStatus.returnExpiringSoon ||
              PurchasePriorityStatus.purchaseGiftEndingSoon =>
                statusColors.danger,
              PurchasePriorityStatus.purchaseGiftAvailable =>
                statusColors.purchaseGift,
              PurchasePriorityStatus.returnAvailable =>
                statusColors.returnActive,
              PurchasePriorityStatus.alreadyReceived ||
              PurchasePriorityStatus.notEligibleYet =>
                statusColors.muted,
            };

            return Card(
              child: ListTile(
                title: Text(item.accountNickname),
                subtitle: Text('${item.mobileName} · ${item.priority.status.label}'),
                leading: CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.18),
                  child: Icon(Icons.shopping_bag_outlined, color: color, size: 18),
                ),
                trailing: FilledButton.tonal(
                  onPressed: () => showUcPurchaseSheet(
                    context,
                    accountId: item.accountId,
                    accountName: item.accountNickname,
                    activePurchaseGift: activeGift,
                  ),
                  child: const Text('Buy UC'),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
