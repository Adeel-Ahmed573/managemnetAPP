import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'core/database/database_provider.dart';
import 'core/notifications/notification_scheduler.dart';
import 'features/backup/data/services/backup_service.dart';
import 'features/settings/data/repositories/sqlite_settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await AppDatabase.openDefault();
  final settings = await SqliteSettingsRepository(database).loadSettings();

  if (!kIsWeb) {
    try {
      await BackupService(database).configureWeeklyAutoBackup(
        enabled: settings.weeklyAutoBackupEnabled,
      );
    } catch (_) {
      // Workmanager unavailable on non-mobile host targets.
    }
    try {
      await NotificationScheduler().initialize();
    } catch (_) {
      // Notification plugin initialization skipped if unsupported on host.
    }
  }

  runApp(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
      ],
      child: const PubgManagerApp(),
    ),
  );
}
