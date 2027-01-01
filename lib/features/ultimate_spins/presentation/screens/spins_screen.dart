import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../domain/entities/spin_models.dart';
import '../../domain/services/priority_service.dart';
import '../providers/spins_provider.dart';

class SpinsScreen extends ConsumerStatefulWidget {
  const SpinsScreen({super.key});

  @override
  ConsumerState<SpinsScreen> createState() => _SpinsScreenState();
}

class _SpinsScreenState extends ConsumerState<SpinsScreen> {
  SpinTaskStatus _selectedStatus = SpinTaskStatus.ready;

  static const _tabs = [
    (SpinTaskStatus.ready, 'Ready'),
    (SpinTaskStatus.missed, 'Missed'),
    (SpinTaskStatus.upcoming, 'Upcoming'),
    (SpinTaskStatus.completed, 'Completed'),
    (SpinTaskStatus.skipped, 'Skipped'),
  ];

  @override
  Widget build(BuildContext context) {
    final spinsAsync = ref.watch(spinsByStatusProvider(_selectedStatus));

    return Scaffold(
      appBar: AppBar(title: const Text('Spin Task Manager')),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                for (final (status, label) in _tabs)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _selectedStatus == status,
                      onSelected: (_) =>
                          setState(() => _selectedStatus = status),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: spinsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (spins) {
                if (spins.isEmpty) {
                  return Center(
                    child: Text(
                      'No ${_selectedStatus.name} spins right now.',
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                  itemCount: spins.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    return SpinTaskCard(spin: spins[index]);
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

class SpinTaskCard extends ConsumerWidget {
  const SpinTaskCard({super.key, required this.spin});

  final SpinTaskItem spin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusColors = context.statusColors;
    final canAct = spin.effectiveStatus != SpinTaskStatus.completed &&
        spin.effectiveStatus != SpinTaskStatus.skipped;

    final badgeColor = switch (spin.effectiveStatus) {
      SpinTaskStatus.ready => statusColors.ready,
      SpinTaskStatus.missed => statusColors.danger,
      SpinTaskStatus.upcoming => statusColors.warning,
      SpinTaskStatus.completed => statusColors.returnActive,
      SpinTaskStatus.skipped => statusColors.muted,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${spin.accountNickname} · ${spin.mobileName}',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'R${spin.round} · Spin ${spin.spinNumber}',
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Date: ${spin.effectiveDate.formatDisplay()}'
              '${spin.isOverridden ? ' (orig: ${spin.calculatedDate.formatDisplay()})' : ''}'
              ' · UC Age ${spin.ucAge}d'
              '${spin.priority.eligibleForPriorityList ? ' · Priority ${spin.priority.score}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              spin.actualReward != null
                  ? 'Actual reward: ${spin.actualReward!.summary()}'
                  : 'Expected reward: ${spin.expectedReward.summary()}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
            if (spin.outsideUltimateWindow && canAct) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColors.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: statusColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Calculated spin date falls outside entered Ultimate window.',
                        style: TextStyle(
                          fontSize: 12,
                          color: statusColors.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (canAct) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => showCompleteSpinSheet(context, ref, spin),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Complete'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => showOverrideSpinDateDialog(
                      context,
                      ref,
                      spin,
                    ),
                    child: const Text('Override Date'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      await ref
                          .read(spinRepositoryProvider)
                          .markSpinSkipped(spin.spinId);
                      ref.read(dataRevisionProvider.notifier).bump();
                    },
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> showCompleteSpinSheet(
  BuildContext context,
  WidgetRef ref,
  SpinTaskItem spin,
) async {
  final gemsCtrl = TextEditingController(text: '${spin.expectedReward.gems}');
  final cardsCtrl = TextEditingController(text: '${spin.expectedReward.cards}');
  final grenadesCtrl =
      TextEditingController(text: '${spin.expectedReward.grenades}');
  final molotovsCtrl =
      TextEditingController(text: '${spin.expectedReward.molotovs}');
  final materialsCtrl =
      TextEditingController(text: '${spin.expectedReward.materials}');
  final notesCtrl = TextEditingController();
  AppDate completedDate = AppDate.today();

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Confirm Actual Rewards · R${spin.round} Spin ${spin.spinNumber}',
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${spin.accountNickname} (${spin.mobileName}) · Prefilled with expected rewards.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: Theme.of(ctx).colorScheme.outlineVariant,
                  ),
                ),
                title: const Text('Completed Date'),
                subtitle: Text(completedDate.formatDisplay()),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final p = await showDatePicker(
                    context: ctx,
                    initialDate: completedDate.toDateTime(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (p != null) {
                    setState(() => completedDate = AppDate.fromDateTime(p));
                  }
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _RewardField('Gems', gemsCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _RewardField('Cards', cardsCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _RewardField('Materials', materialsCtrl)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _RewardField('Grenades', grenadesCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: _RewardField('Molotovs', molotovsCtrl)),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes (Optional)'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    final bundle = RewardBundle(
                      gems: int.tryParse(gemsCtrl.text.trim()) ?? 0,
                      cards: int.tryParse(cardsCtrl.text.trim()) ?? 0,
                      grenades: int.tryParse(grenadesCtrl.text.trim()) ?? 0,
                      molotovs: int.tryParse(molotovsCtrl.text.trim()) ?? 0,
                      materials: int.tryParse(materialsCtrl.text.trim()) ?? 0,
                    );
                    try {
                      await ref.read(spinRepositoryProvider).completeSpin(
                            spinId: spin.spinId,
                            actualReward: bundle,
                            completedDate: completedDate,
                            notes: notesCtrl.text.trim(),
                          );
                      ref.read(dataRevisionProvider.notifier).bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    } on AppException catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text(e.message)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Confirm & Credit Collections'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  disposeControllersLater([
    gemsCtrl,
    cardsCtrl,
    grenadesCtrl,
    molotovsCtrl,
    materialsCtrl,
    notesCtrl,
  ]);
}

Future<void> showOverrideSpinDateDialog(
  BuildContext context,
  WidgetRef ref,
  SpinTaskItem spin,
) async {
  AppDate pickedDate = spin.effectiveDate;
  final reasonCtrl = TextEditingController(text: spin.overrideReason ?? '');

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('Override Date · R${spin.round} Spin ${spin.spinNumber}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Original calculated date: ${spin.calculatedDate.formatDisplay()} '
              '(preserved for reference)',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Actual Spin Date'),
              subtitle: Text(pickedDate.formatDisplay()),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () async {
                final p = await showDatePicker(
                  context: ctx,
                  initialDate: pickedDate.toDateTime(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (p != null) {
                  setState(() => pickedDate = AppDate.fromDateTime(p));
                }
              },
            ),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Override Reason *',
                hintText: 'e.g. Ultimate event starts later',
              ),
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
              if (reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Save Override'),
          ),
        ],
      ),
    ),
  );

  if (confirmed == true) {
    await ref.read(spinRepositoryProvider).overrideSpinDate(
          spinId: spin.spinId,
          newDate: pickedDate,
          reason: reasonCtrl.text.trim(),
        );
    ref.read(dataRevisionProvider.notifier).bump();
  }
  disposeControllersLater([reasonCtrl]);
}

class _RewardField extends StatelessWidget {
  const _RewardField(this.label, this.controller);

  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label),
    );
  }
}
