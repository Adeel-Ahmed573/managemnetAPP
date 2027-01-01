import 'package:sqflite/sqflite.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/database/app_database.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';

class SqliteSettingsRepository implements SettingsRepository {
  SqliteSettingsRepository(this._database);

  final AppDatabase _database;

  @override
  Future<AppSettings> loadSettings() async {
    final kvRows = await _database.db.query(DbTables.appSettings);
    final notifRows = await _database.db.query(DbTables.notificationSettings);

    final kv = <String, String>{
      for (final row in kvRows) row['key'] as String: row['value'] as String,
    };
    final notifMap = <String, bool>{
      for (final row in notifRows)
        row['type'] as String: (row['enabled'] as int) == 1,
    };

    return AppSettings.fromMaps(kv, notifMap);
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _database.db.transaction((txn) async {
      final kv = settings.toKeyValueMap();
      for (final entry in kv.entries) {
        await txn.insert(
          DbTables.appSettings,
          {'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (settings.lastBackupIso == null) {
        await txn.delete(
          DbTables.appSettings,
          where: 'key = ?',
          whereArgs: [SettingKeys.lastBackupIso],
        );
      }
      if (settings.pendingDriveUploadPath == null) {
        await txn.delete(
          DbTables.appSettings,
          where: 'key = ?',
          whereArgs: [SettingKeys.pendingDriveUploadPath],
        );
      }

      for (final entry in settings.notificationToggles.entries) {
        await txn.insert(
          DbTables.notificationSettings,
          {'type': entry.key.key, 'enabled': entry.value ? 1 : 0},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> setNotificationEnabled(
    NotificationType type,
    bool enabled,
  ) async {
    await _database.db.insert(
      DbTables.notificationSettings,
      {'type': type.key, 'enabled': enabled ? 1 : 0},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> setSingleValue(String key, String? value) async {
    if (value == null) {
      await _database.db.delete(
        DbTables.appSettings,
        where: 'key = ?',
        whereArgs: [key],
      );
      return;
    }
    await _database.db.insert(
      DbTables.appSettings,
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<AppSettings> resetToDefaults() async {
    final defaults = AppSettings.defaults();
    await saveSettings(defaults);
    return defaults;
  }
}
