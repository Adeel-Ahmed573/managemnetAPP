import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/database_provider.dart';
import '../../data/repositories/sqlite_settings_repository.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SqliteSettingsRepository(ref.watch(appDatabaseProvider));
});

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    return ref.watch(settingsRepositoryProvider).loadSettings();
  }

  Future<void> updateSettings(AppSettings updated) async {
    await ref.read(settingsRepositoryProvider).saveSettings(updated);
    state = AsyncData(updated);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final current = state.value ?? await future;
    await updateSettings(current.copyWith(themeMode: mode));
  }

  Future<void> setNotificationToggle(
    NotificationType type,
    bool enabled,
  ) async {
    final current = state.value ?? await future;
    await ref
        .read(settingsRepositoryProvider)
        .setNotificationEnabled(type, enabled);
    final updatedToggles = Map<NotificationType, bool>.from(
      current.notificationToggles,
    )..[type] = enabled;
    state = AsyncData(current.copyWith(notificationToggles: updatedToggles));
  }

  Future<void> setRewardRule(
    int round,
    int spinNumber,
    RewardBundle bundle,
  ) async {
    final current = state.value ?? await future;
    final key = AppSettings.rewardRuleKey(round, spinNumber);
    final updatedRules = Map<String, RewardBundle>.from(current.rewardRules);
    if (bundle.isEmpty) {
      updatedRules.remove(key);
    } else {
      updatedRules[key] = bundle;
    }
    await updateSettings(current.copyWith(rewardRules: updatedRules));
  }

  Future<void> resetToDefaults() async {
    final defaults =
        await ref.read(settingsRepositoryProvider).resetToDefaults();
    state = AsyncData(defaults);
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
