import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';

/// Reward bundle for a single spin (gems, cards, grenades, molotovs, materials).
class RewardBundle {
  const RewardBundle({
    this.gems = 0,
    this.cards = 0,
    this.grenades = 0,
    this.molotovs = 0,
    this.materials = 0,
  });

  static const RewardBundle zero = RewardBundle();

  final int gems;
  final int cards;
  final int grenades;
  final int molotovs;
  final int materials;

  bool get isEmpty =>
      gems == 0 &&
      cards == 0 &&
      grenades == 0 &&
      molotovs == 0 &&
      materials == 0;

  Map<String, dynamic> toJson() => {
        'gems': gems,
        'cards': cards,
        'grenades': grenades,
        'molotovs': molotovs,
        'materials': materials,
      };

  factory RewardBundle.fromJson(Map<String, dynamic> json) => RewardBundle(
        gems: (json['gems'] as num?)?.toInt() ?? 0,
        cards: (json['cards'] as num?)?.toInt() ?? 0,
        grenades: (json['grenades'] as num?)?.toInt() ?? 0,
        molotovs: (json['molotovs'] as num?)?.toInt() ?? 0,
        materials: (json['materials'] as num?)?.toInt() ?? 0,
      );

  RewardBundle copyWith({
    int? gems,
    int? cards,
    int? grenades,
    int? molotovs,
    int? materials,
  }) {
    return RewardBundle(
      gems: gems ?? this.gems,
      cards: cards ?? this.cards,
      grenades: grenades ?? this.grenades,
      molotovs: molotovs ?? this.molotovs,
      materials: materials ?? this.materials,
    );
  }

  String summary() {
    final parts = <String>[];
    if (gems > 0) parts.add('$gems gem${gems == 1 ? '' : 's'}');
    if (cards > 0) parts.add('$cards card${cards == 1 ? '' : 's'}');
    if (grenades > 0) parts.add('$grenades grenade${grenades == 1 ? '' : 's'}');
    if (molotovs > 0) parts.add('$molotovs Molotov${molotovs == 1 ? '' : 's'}');
    if (materials > 0) {
      parts.add('$materials material${materials == 1 ? '' : 's'}');
    }
    return parts.isEmpty ? 'None' : parts.join(', ');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RewardBundle &&
          gems == other.gems &&
          cards == other.cards &&
          grenades == other.grenades &&
          molotovs == other.molotovs &&
          materials == other.materials;

  @override
  int get hashCode => Object.hash(gems, cards, grenades, molotovs, materials);
}

/// All configurable business rules and app preferences (Section 3).
/// Every calculation service receives [AppSettings] as input; nothing is
/// hardcoded in screens or widgets.
class AppSettings {
  const AppSettings({
    required this.ucPurchaseQuantity,
    required this.purchaseGiftBonusUc,
    required this.returnBonusUc,
    required this.returnInactiveDays,
    required this.returnSafetyBufferDays,
    required this.returnDurationDays,
    required this.ultimateStartDay,
    required this.spinsPerRound,
    required this.round1FirstSpinAge,
    required this.round2FirstSpinAge,
    required this.ucCutoffAge,
    required this.cardPopularityValue,
    required this.rewardRules,
    required this.currency,
    required this.themeMode,
    required this.reminderHour,
    required this.reminderMinute,
    required this.weeklyAutoBackupEnabled,
    required this.googleDriveBackupEnabled,
    required this.notificationToggles,
    this.lastBackupIso,
    this.pendingDriveUploadPath,
  });

  final int ucPurchaseQuantity;
  final int purchaseGiftBonusUc;
  final int returnBonusUc;
  final int returnInactiveDays;
  final int returnSafetyBufferDays;
  final int returnDurationDays;
  final int ultimateStartDay;
  final int spinsPerRound;
  final int round1FirstSpinAge;
  final int round2FirstSpinAge;
  final int ucCutoffAge;
  final int cardPopularityValue;

  /// Key format: `"round1_spin1"`, `"round1_spin10"`, `"round2_spin1"`, etc.
  final Map<String, RewardBundle> rewardRules;
  final String currency;
  final ThemeMode themeMode;
  final int reminderHour;
  final int reminderMinute;
  final bool weeklyAutoBackupEnabled;
  final bool googleDriveBackupEnabled;
  final Map<NotificationType, bool> notificationToggles;
  final String? lastBackupIso;
  final String? pendingDriveUploadPath;

  int get defaultTotalPurchaseUc =>
      ucPurchaseQuantity + purchaseGiftBonusUc + returnBonusUc;

  int get returnWorkingInactiveDays =>
      returnInactiveDays + returnSafetyBufferDays;

  static String rewardRuleKey(int round, int spinNumber) =>
      'round${round}_spin$spinNumber';

  RewardBundle rewardFor(int round, int spinNumber) =>
      rewardRules[rewardRuleKey(round, spinNumber)] ?? RewardBundle.zero;

  static Map<String, RewardBundle> defaultRewardRules() => {
        // Section 2.8: Tier 16 (Round 1)
        rewardRuleKey(1, 1): const RewardBundle(
          gems: 1,
          cards: 1,
          grenades: 1,
          molotovs: 1,
          materials: 1,
        ),
        rewardRuleKey(1, 10): const RewardBundle(
          gems: 1,
          cards: 1,
          materials: 1,
        ),
        // Section 2.8: Tier 41 (Round 2)
        rewardRuleKey(2, 1): const RewardBundle(
          gems: 1,
          cards: 1,
          materials: 1,
        ),
        rewardRuleKey(2, 10): const RewardBundle(
          gems: 1,
          cards: 1,
          materials: 1,
        ),
      };

  factory AppSettings.defaults() => AppSettings(
        ucPurchaseQuantity: 60,
        purchaseGiftBonusUc: 60,
        returnBonusUc: 60,
        returnInactiveDays: 7,
        returnSafetyBufferDays: 1,
        returnDurationDays: 20,
        ultimateStartDay: 25,
        spinsPerRound: 10,
        round1FirstSpinAge: 16,
        round2FirstSpinAge: 41,
        ucCutoffAge: 60,
        cardPopularityValue: 50000,
        rewardRules: defaultRewardRules(),
        currency: 'PKR',
        themeMode: ThemeMode.dark,
        reminderHour: 9,
        reminderMinute: 0,
        weeklyAutoBackupEnabled: true,
        googleDriveBackupEnabled: true,
        notificationToggles: {
          for (final type in NotificationType.values) type: true,
        },
      );

  AppSettings copyWith({
    int? ucPurchaseQuantity,
    int? purchaseGiftBonusUc,
    int? returnBonusUc,
    int? returnInactiveDays,
    int? returnSafetyBufferDays,
    int? returnDurationDays,
    int? ultimateStartDay,
    int? spinsPerRound,
    int? round1FirstSpinAge,
    int? round2FirstSpinAge,
    int? ucCutoffAge,
    int? cardPopularityValue,
    Map<String, RewardBundle>? rewardRules,
    String? currency,
    ThemeMode? themeMode,
    int? reminderHour,
    int? reminderMinute,
    bool? weeklyAutoBackupEnabled,
    bool? googleDriveBackupEnabled,
    Map<NotificationType, bool>? notificationToggles,
    String? lastBackupIso,
    bool clearLastBackupIso = false,
    String? pendingDriveUploadPath,
    bool clearPendingDriveUploadPath = false,
  }) {
    return AppSettings(
      ucPurchaseQuantity: ucPurchaseQuantity ?? this.ucPurchaseQuantity,
      purchaseGiftBonusUc: purchaseGiftBonusUc ?? this.purchaseGiftBonusUc,
      returnBonusUc: returnBonusUc ?? this.returnBonusUc,
      returnInactiveDays: returnInactiveDays ?? this.returnInactiveDays,
      returnSafetyBufferDays:
          returnSafetyBufferDays ?? this.returnSafetyBufferDays,
      returnDurationDays: returnDurationDays ?? this.returnDurationDays,
      ultimateStartDay: ultimateStartDay ?? this.ultimateStartDay,
      spinsPerRound: spinsPerRound ?? this.spinsPerRound,
      round1FirstSpinAge: round1FirstSpinAge ?? this.round1FirstSpinAge,
      round2FirstSpinAge: round2FirstSpinAge ?? this.round2FirstSpinAge,
      ucCutoffAge: ucCutoffAge ?? this.ucCutoffAge,
      cardPopularityValue: cardPopularityValue ?? this.cardPopularityValue,
      rewardRules: rewardRules ?? this.rewardRules,
      currency: currency ?? this.currency,
      themeMode: themeMode ?? this.themeMode,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      weeklyAutoBackupEnabled:
          weeklyAutoBackupEnabled ?? this.weeklyAutoBackupEnabled,
      googleDriveBackupEnabled:
          googleDriveBackupEnabled ?? this.googleDriveBackupEnabled,
      notificationToggles: notificationToggles ?? this.notificationToggles,
      lastBackupIso:
          clearLastBackupIso ? null : (lastBackupIso ?? this.lastBackupIso),
      pendingDriveUploadPath: clearPendingDriveUploadPath
          ? null
          : (pendingDriveUploadPath ?? this.pendingDriveUploadPath),
    );
  }

  Map<String, String> toKeyValueMap() {
    final encodedRewards = jsonEncode({
      for (final entry in rewardRules.entries) entry.key: entry.value.toJson(),
    });
    final map = <String, String>{
      SettingKeys.ucPurchaseQuantity: '$ucPurchaseQuantity',
      SettingKeys.purchaseGiftBonusUc: '$purchaseGiftBonusUc',
      SettingKeys.returnBonusUc: '$returnBonusUc',
      SettingKeys.returnInactiveDays: '$returnInactiveDays',
      SettingKeys.returnSafetyBufferDays: '$returnSafetyBufferDays',
      SettingKeys.returnDurationDays: '$returnDurationDays',
      SettingKeys.ultimateStartDay: '$ultimateStartDay',
      SettingKeys.spinsPerRound: '$spinsPerRound',
      SettingKeys.round1FirstSpinAge: '$round1FirstSpinAge',
      SettingKeys.round2FirstSpinAge: '$round2FirstSpinAge',
      SettingKeys.ucCutoffAge: '$ucCutoffAge',
      SettingKeys.cardPopularityValue: '$cardPopularityValue',
      SettingKeys.rewardRulesJson: encodedRewards,
      SettingKeys.currency: currency,
      SettingKeys.themeMode: themeMode == ThemeMode.light ? 'light' : 'dark',
      SettingKeys.reminderHour: '$reminderHour',
      SettingKeys.reminderMinute: '$reminderMinute',
      SettingKeys.weeklyAutoBackupEnabled: weeklyAutoBackupEnabled ? '1' : '0',
      SettingKeys.googleDriveBackupEnabled:
          googleDriveBackupEnabled ? '1' : '0',
    };
    if (lastBackupIso != null) {
      map[SettingKeys.lastBackupIso] = lastBackupIso!;
    }
    if (pendingDriveUploadPath != null) {
      map[SettingKeys.pendingDriveUploadPath] = pendingDriveUploadPath!;
    }
    return map;
  }

  factory AppSettings.fromMaps(
    Map<String, String> kv,
    Map<String, bool> notifMap,
  ) {
    final defaults = AppSettings.defaults();

    int readInt(String key, int fallback) =>
        int.tryParse(kv[key] ?? '') ?? fallback;

    bool readBool(String key, bool fallback) {
      final raw = kv[key];
      if (raw == null) return fallback;
      return raw == '1' || raw.toLowerCase() == 'true';
    }

    Map<String, RewardBundle> parsedRewards = defaults.rewardRules;
    final rawRewards = kv[SettingKeys.rewardRulesJson];
    if (rawRewards != null && rawRewards.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRewards) as Map<String, dynamic>;
        parsedRewards = {
          for (final e in decoded.entries)
            e.key: RewardBundle.fromJson(e.value as Map<String, dynamic>),
        };
      } catch (_) {
        parsedRewards = defaults.rewardRules;
      }
    }

    final toggles = <NotificationType, bool>{
      for (final type in NotificationType.values)
        type: notifMap[type.key] ?? true,
    };

    return AppSettings(
      ucPurchaseQuantity:
          readInt(SettingKeys.ucPurchaseQuantity, defaults.ucPurchaseQuantity),
      purchaseGiftBonusUc: readInt(
        SettingKeys.purchaseGiftBonusUc,
        defaults.purchaseGiftBonusUc,
      ),
      returnBonusUc: readInt(SettingKeys.returnBonusUc, defaults.returnBonusUc),
      returnInactiveDays:
          readInt(SettingKeys.returnInactiveDays, defaults.returnInactiveDays),
      returnSafetyBufferDays: readInt(
        SettingKeys.returnSafetyBufferDays,
        defaults.returnSafetyBufferDays,
      ),
      returnDurationDays:
          readInt(SettingKeys.returnDurationDays, defaults.returnDurationDays),
      ultimateStartDay:
          readInt(SettingKeys.ultimateStartDay, defaults.ultimateStartDay),
      spinsPerRound: readInt(SettingKeys.spinsPerRound, defaults.spinsPerRound),
      round1FirstSpinAge:
          readInt(SettingKeys.round1FirstSpinAge, defaults.round1FirstSpinAge),
      round2FirstSpinAge:
          readInt(SettingKeys.round2FirstSpinAge, defaults.round2FirstSpinAge),
      ucCutoffAge: readInt(SettingKeys.ucCutoffAge, defaults.ucCutoffAge),
      cardPopularityValue: readInt(
        SettingKeys.cardPopularityValue,
        defaults.cardPopularityValue,
      ),
      rewardRules: parsedRewards,
      currency: kv[SettingKeys.currency] ?? defaults.currency,
      themeMode: (kv[SettingKeys.themeMode] == 'light')
          ? ThemeMode.light
          : ThemeMode.dark,
      reminderHour: readInt(SettingKeys.reminderHour, defaults.reminderHour),
      reminderMinute:
          readInt(SettingKeys.reminderMinute, defaults.reminderMinute),
      weeklyAutoBackupEnabled: readBool(
        SettingKeys.weeklyAutoBackupEnabled,
        defaults.weeklyAutoBackupEnabled,
      ),
      googleDriveBackupEnabled: readBool(
        SettingKeys.googleDriveBackupEnabled,
        defaults.googleDriveBackupEnabled,
      ),
      notificationToggles: toggles,
      lastBackupIso: kv[SettingKeys.lastBackupIso],
      pendingDriveUploadPath: kv[SettingKeys.pendingDriveUploadPath],
    );
  }
}
