import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          IconButton(
            tooltip: 'Reset all rules to defaults',
            icon: const Icon(Icons.restore),
            onPressed: () => _confirmReset(context, ref),
          ),
        ],
      ),
      body: settingsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Failed to load settings: $err')),
        data: (settings) => _SettingsBody(settings: settings),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Settings?'),
        content: const Text(
          'This restores all UC rules, Return/Ultimate defaults, reward '
          'quantities, currency, theme, and notification toggles to defaults. '
          'Your accounts and history will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(settingsProvider.notifier).resetToDefaults();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings restored to defaults')),
        );
      }
    }
  }
}

class _SettingsBody extends ConsumerWidget {
  const _SettingsBody({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(settingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _SectionCard(
          title: 'Appearance & Currency',
          icon: Icons.palette_outlined,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark Theme'),
              subtitle: const Text('Dark mode is enabled by default'),
              value: settings.themeMode == ThemeMode.dark,
              onChanged: (isDark) => notifier.setThemeMode(
                isDark ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Currency'),
              subtitle: const Text('Used across Finance, Sales, and Reports'),
              trailing: Chip(label: Text(settings.currency)),
              onTap: () => _editTextSetting(
                context,
                title: 'Currency Code',
                initialValue: settings.currency,
                hint: 'e.g. PKR, USD',
                onSave: (val) => notifier.updateSettings(
                  settings.copyWith(currency: val.toUpperCase()),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'UC Purchase Defaults',
          icon: Icons.monetization_on_outlined,
          children: [
            _IntSettingTile(
              title: 'UC Purchase Quantity',
              value: settings.ucPurchaseQuantity,
              suffix: 'UC',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(ucPurchaseQuantity: v),
              ),
            ),
            _IntSettingTile(
              title: 'Purchase Gift Bonus UC',
              value: settings.purchaseGiftBonusUc,
              suffix: 'UC',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(purchaseGiftBonusUc: v),
              ),
            ),
            _IntSettingTile(
              title: 'Return Bonus UC',
              value: settings.returnBonusUc,
              suffix: 'UC',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(returnBonusUc: v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Default total per cycle: ${settings.defaultTotalPurchaseUc} UC',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Spin Rounds & UC Age Rules',
          icon: Icons.casino_outlined,
          children: [
            _IntSettingTile(
              title: 'Round 1 First-Spin UC Age',
              value: settings.round1FirstSpinAge,
              suffix: 'days',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(round1FirstSpinAge: v),
              ),
            ),
            _IntSettingTile(
              title: 'Round 2 First-Spin UC Age',
              value: settings.round2FirstSpinAge,
              suffix: 'days',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(round2FirstSpinAge: v),
              ),
            ),
            _IntSettingTile(
              title: 'Spins Per Round',
              value: settings.spinsPerRound,
              suffix: 'spins',
              min: 1,
              max: 30,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(spinsPerRound: v),
              ),
            ),
            _IntSettingTile(
              title: 'UC Cutoff Age (Reload Required)',
              value: settings.ucCutoffAge,
              suffix: 'days',
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(ucCutoffAge: v),
              ),
            ),
            _IntSettingTile(
              title: 'Ultimate Event Default Start Day',
              subtitle: 'Prefill only (e.g. 25th to 24th of next month)',
              value: settings.ultimateStartDay,
              suffix: 'of month',
              min: 1,
              max: 28,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(ultimateStartDay: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Return Event Rules',
          icon: Icons.history_toggle_off,
          children: [
            _IntSettingTile(
              title: 'In-Game Inactive Days',
              value: settings.returnInactiveDays,
              suffix: 'days',
              min: 1,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(returnInactiveDays: v),
              ),
            ),
            _IntSettingTile(
              title: 'Safety Buffer Days',
              subtitle:
                  'Working rule = ${settings.returnWorkingInactiveDays} inactive days',
              value: settings.returnSafetyBufferDays,
              suffix: 'days',
              min: 0,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(returnSafetyBufferDays: v),
              ),
            ),
            _IntSettingTile(
              title: 'Return Active Duration',
              value: settings.returnDurationDays,
              suffix: 'days',
              min: 1,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(returnDurationDays: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Collections & Expected Spin Rewards',
          icon: Icons.card_giftcard_outlined,
          children: [
            _IntSettingTile(
              title: 'Popularity Card Value',
              subtitle:
                  'Display conversion only (${PopularityParser.formatFull(settings.cardPopularityValue)} pop / card)',
              value: settings.cardPopularityValue,
              suffix: 'pop',
              min: 1,
              onSave: (v) => notifier.updateSettings(
                settings.copyWith(cardPopularityValue: v),
              ),
            ),
            const Divider(height: 16),
            Text(
              'Expected Rewards by Round & Spin',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            _RewardRoundSection(
              round: 1,
              tierAge: settings.round1FirstSpinAge,
              settings: settings,
            ),
            const SizedBox(height: 8),
            _RewardRoundSection(
              round: 2,
              tierAge: settings.round2FirstSpinAge,
              settings: settings,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Notifications (Local Offline)',
          icon: Icons.notifications_active_outlined,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Daily Reminder Time'),
              subtitle: const Text('Device local clock time for daily alerts'),
              trailing: Chip(
                label: Text(
                  '${settings.reminderHour.toString().padLeft(2, '0')}:'
                  '${settings.reminderMinute.toString().padLeft(2, '0')}',
                ),
              ),
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(
                    hour: settings.reminderHour,
                    minute: settings.reminderMinute,
                  ),
                );
                if (picked != null) {
                  await notifier.updateSettings(
                    settings.copyWith(
                      reminderHour: picked.hour,
                      reminderMinute: picked.minute,
                    ),
                  );
                }
              },
            ),
            const Divider(height: 1),
            for (final type in NotificationType.values)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(type.label),
                subtitle: Text(type.description),
                value: settings.notificationToggles[type] ?? true,
                onChanged: (enabled) =>
                    notifier.setNotificationToggle(type, enabled),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: 'Backup Preferences',
          icon: Icons.cloud_upload_outlined,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Weekly Automatic Backup'),
              subtitle: const Text('Saves a local SQLite copy every 7 days'),
              value: settings.weeklyAutoBackupEnabled,
              onChanged: (enabled) => notifier.updateSettings(
                settings.copyWith(weeklyAutoBackupEnabled: enabled),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Upload Backups to Google Drive'),
              subtitle: const Text(
                'Uses app data folder when online; retries if offline',
              ),
              value: settings.googleDriveBackupEnabled,
              onChanged: (enabled) => notifier.updateSettings(
                settings.copyWith(googleDriveBackupEnabled: enabled),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _editTextSetting(
    BuildContext context, {
    required String title,
    required String initialValue,
    required String hint,
    required Future<void> Function(String) onSave,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          textCapitalization: TextCapitalization.characters,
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
    if (saved != null) {
      await onSave(saved);
    }
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _IntSettingTile extends StatelessWidget {
  const _IntSettingTile({
    required this.title,
    required this.value,
    required this.suffix,
    required this.onSave,
    this.subtitle,
    this.min = 0,
    this.max = 100000000,
  });

  final String title;
  final String? subtitle;
  final int value;
  final String suffix;
  final int min;
  final int max;
  final Future<void> Function(int) onSave;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Chip(
        label: Text('${PopularityParser.formatFull(value)} $suffix'),
      ),
      onTap: () async {
        final controller = TextEditingController(text: '$value');
        final parsed = await showDialog<int>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(suffixText: suffix),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final v = int.tryParse(controller.text.trim());
                  if (v != null && v >= min && v <= max) {
                    Navigator.pop(ctx, v);
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
        disposeControllersLater([controller]);
        if (parsed != null) {
          await onSave(parsed);
        }
      },
    );
  }
}

class _RewardRoundSection extends ConsumerWidget {
  const _RewardRoundSection({
    required this.round,
    required this.tierAge,
    required this.settings,
  });

  final int round;
  final int tierAge;
  final AppSettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('Round $round (UC age $tierAge tier)'),
      subtitle: Text(
        'Spin 1: ${settings.rewardFor(round, 1).summary()} · '
        'Spin ${settings.spinsPerRound}: '
        '${settings.rewardFor(round, settings.spinsPerRound).summary()}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        for (int spin = 1; spin <= settings.spinsPerRound; spin++)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 8, right: 0),
            title: Text('Spin $spin'),
            subtitle: Text(settings.rewardFor(round, spin).summary()),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: () => _editRewardBundle(
              context,
              ref,
              round: round,
              spinNumber: spin,
              initial: settings.rewardFor(round, spin),
            ),
          ),
      ],
    );
  }

  Future<void> _editRewardBundle(
    BuildContext context,
    WidgetRef ref, {
    required int round,
    required int spinNumber,
    required RewardBundle initial,
  }) async {
    final gemsCtrl = TextEditingController(text: '${initial.gems}');
    final cardsCtrl = TextEditingController(text: '${initial.cards}');
    final grenadesCtrl = TextEditingController(text: '${initial.grenades}');
    final molotovsCtrl = TextEditingController(text: '${initial.molotovs}');
    final materialsCtrl = TextEditingController(text: '${initial.materials}');

    final updated = await showDialog<RewardBundle>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Round $round · Spin $spinNumber Rewards'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _NumField(label: 'Gems', controller: gemsCtrl),
              const SizedBox(height: 8),
              _NumField(label: 'Popularity Cards', controller: cardsCtrl),
              const SizedBox(height: 8),
              _NumField(label: 'Grenades', controller: grenadesCtrl),
              const SizedBox(height: 8),
              _NumField(label: 'Molotovs', controller: molotovsCtrl),
              const SizedBox(height: 8),
              _NumField(label: 'Materials', controller: materialsCtrl),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(
                ctx,
                RewardBundle(
                  gems: int.tryParse(gemsCtrl.text.trim()) ?? 0,
                  cards: int.tryParse(cardsCtrl.text.trim()) ?? 0,
                  grenades: int.tryParse(grenadesCtrl.text.trim()) ?? 0,
                  molotovs: int.tryParse(molotovsCtrl.text.trim()) ?? 0,
                  materials: int.tryParse(materialsCtrl.text.trim()) ?? 0,
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    disposeControllersLater([
      gemsCtrl,
      cardsCtrl,
      grenadesCtrl,
      molotovsCtrl,
      materialsCtrl,
    ]);

    if (updated != null) {
      await ref
          .read(settingsProvider.notifier)
          .setRewardRule(round, spinNumber, updated);
    }
  }
}

class _NumField extends StatelessWidget {
  const _NumField({required this.label, required this.controller});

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
