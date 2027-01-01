/// Central constants for database tables, settings keys, notification types,
/// and route paths.
class DbTables {
  DbTables._();

  static const String databaseName = 'pubg_manager.db';
  static const int databaseVersion = 1;

  static const String mobiles = 'mobiles';
  static const String accounts = 'accounts';
  static const String ucCycles = 'uc_cycles';
  static const String eventDefinitions = 'event_definitions';
  static const String accountEvents = 'account_events';
  static const String spinRecords = 'spin_records';
  static const String rewardTransactions = 'reward_transactions';
  static const String collectionTransactions = 'collection_transactions';
  static const String sales = 'sales';
  static const String financialTransactions = 'financial_transactions';
  static const String notificationSettings = 'notification_settings';
  static const String appSettings = 'app_settings';
}

class SettingKeys {
  SettingKeys._();

  static const String ucPurchaseQuantity = 'uc_purchase_quantity';
  static const String purchaseGiftBonusUc = 'purchase_gift_bonus_uc';
  static const String returnBonusUc = 'return_bonus_uc';
  static const String returnInactiveDays = 'return_inactive_days';
  static const String returnSafetyBufferDays = 'return_safety_buffer_days';
  static const String returnDurationDays = 'return_duration_days';
  static const String ultimateStartDay = 'ultimate_start_day';
  static const String spinsPerRound = 'spins_per_round';
  static const String round1FirstSpinAge = 'round1_first_spin_age';
  static const String round2FirstSpinAge = 'round2_first_spin_age';
  static const String ucCutoffAge = 'uc_cutoff_age';
  static const String cardPopularityValue = 'card_popularity_value';
  static const String rewardRulesJson = 'reward_rules_json';
  static const String currency = 'currency';
  static const String themeMode = 'theme_mode';
  static const String reminderHour = 'reminder_hour';
  static const String reminderMinute = 'reminder_minute';
  static const String weeklyAutoBackupEnabled = 'weekly_auto_backup_enabled';
  static const String googleDriveBackupEnabled = 'google_drive_backup_enabled';
  static const String lastBackupIso = 'last_backup_iso';
  static const String pendingDriveUploadPath = 'pending_drive_upload_path';
}

enum NotificationType {
  ucPurchaseOpportunity(
    'uc_purchase_opportunity',
    'UC Purchase Opportunity',
    'Both Purchase Gift and Return are active',
  ),
  purchaseGiftStarting(
    'purchase_gift_starting',
    'Purchase Gift Starting',
    'Purchase Gift event is approaching or starting',
  ),
  purchaseGiftEnding(
    'purchase_gift_ending',
    'Purchase Gift Ending',
    'Purchase Gift event is about to end',
  ),
  returnActivation(
    'return_activation',
    'Return Activation',
    'Account reaches working Return activation date',
  ),
  returnExpiry(
    'return_expiry',
    'Return Expiry',
    'Active Return event is expiring soon',
  ),
  day16Eligibility(
    'day16_eligibility',
    '16-Day Eligibility',
    'UC reaches Round 1 eligibility age',
  ),
  firstSpin(
    'first_spin',
    'First Spin Ready',
    'First spin of an active round is due today',
  ),
  tenthSpin(
    'tenth_spin',
    '10th Spin Ready',
    '10th (final) spin of an active round is due today',
  ),
  day41Opportunity(
    'day41_opportunity',
    '41-Day Opportunity',
    'UC reaches Round 2 (41-day tier) eligibility age',
  ),
  day60Cutoff(
    'day60_cutoff',
    '60-Day Cutoff',
    'UC reaches the 60-day cutoff mark',
  ),
  ucReload(
    'uc_reload',
    'UC Reload Required',
    'Account requires a fresh UC reload',
  ),
  missedSpin(
    'missed_spin',
    'Missed Spin',
    'Scheduled spin was missed and needs attention',
  );

  const NotificationType(this.key, this.label, this.description);

  final String key;
  final String label;
  final String description;

  static NotificationType? fromKey(String key) {
    for (final value in values) {
      if (value.key == key) return value;
    }
    return null;
  }
}

class AccountCategories {
  AccountCategories._();

  static const String level30Plus = '30+';
  static const String level40Plus = '40+';
  static const String level50Plus = '50+';

  static const List<String> all = [level30Plus, level40Plus, level50Plus];

  static String suggestForLevel(int? level) {
    if (level == null || level < 40) return level30Plus;
    if (level < 50) return level40Plus;
    return level50Plus;
  }
}

class AccountStatuses {
  AccountStatuses._();

  static const String active = 'Active';
  static const String inactive = 'Inactive';
  static const String sold = 'Sold';
  static const String archived = 'Archived';

  static const List<String> all = [active, inactive, sold, archived];
}

class CollectionCounters {
  CollectionCounters._();

  static const String mixedPop = 'mixed_pop';
  static const String cards = 'cards';
  static const String votes = 'votes';
  static const String gems = 'gems';
  static const String materials = 'materials';
  static const String grenades = 'grenades';
  static const String molotovs = 'molotovs';

  static const List<String> all = [
    mixedPop,
    cards,
    votes,
    gems,
    materials,
    grenades,
    molotovs,
  ];

  static String labelOf(String counter) {
    switch (counter) {
      case mixedPop:
        return 'Mixed Popularity';
      case cards:
        return 'Popularity Cards';
      case votes:
        return 'Votes';
      case gems:
        return 'Gems';
      case materials:
        return 'Materials';
      case grenades:
        return 'Grenades';
      case molotovs:
        return 'Molotovs';
      default:
        return counter;
    }
  }
}

class AppRoutes {
  AppRoutes._();

  static const String dashboard = '/dashboard';
  static const String mobiles = '/mobiles';
  static const String accounts = '/accounts';
  static const String events = '/events';
  static const String finance = '/finance';

  // Drawer routes
  static const String spins = '/spins';
  static const String sales = '/sales';
  static const String reports = '/reports';
  static const String importExport = '/import-export';
  static const String backup = '/backup';
  static const String settings = '/settings';
}
