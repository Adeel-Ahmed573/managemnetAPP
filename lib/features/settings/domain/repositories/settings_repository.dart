import '../../../../core/constants/app_constants.dart';
import '../entities/app_settings.dart';

abstract class SettingsRepository {
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<void> setNotificationEnabled(NotificationType type, bool enabled);
  Future<void> setSingleValue(String key, String? value);
  Future<AppSettings> resetToDefaults();
}
