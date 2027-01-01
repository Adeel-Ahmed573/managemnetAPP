import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/app.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/database/database_provider.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/core/utilities/popularity_parser.dart';
import 'package:pubg_app/features/settings/data/repositories/sqlite_settings_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('AppDate calendar arithmetic', () {
    test('handles month and year rollovers and leap years accurately', () {
      expect(AppDate.isLeapYear(2024), isTrue);
      expect(AppDate.isLeapYear(2025), isFalse);
      expect(AppDate.isLeapYear(2000), isTrue);
      expect(AppDate.isLeapYear(1900), isFalse);

      final jan31 = AppDate(2025, 1, 31);
      expect(jan31.addDays(1), AppDate(2025, 2, 1));
      expect(jan31.addDays(28), AppDate(2025, 2, 28));
      expect(jan31.addDays(29), AppDate(2025, 3, 1));

      final feb28Leap = AppDate(2024, 2, 28);
      expect(feb28Leap.addDays(1), AppDate(2024, 2, 29));
      expect(feb28Leap.addDays(2), AppDate(2024, 3, 1));

      final dec31 = AppDate(2026, 12, 31);
      expect(dec31.addDays(1), AppDate(2027, 1, 1));
      expect(AppDate(2027, 1, 1).differenceInDays(dec31), 1);

      expect(AppDate.endOfMonth(2024, 2), AppDate(2024, 2, 29));
      expect(AppDate.endOfMonth(2025, 2), AppDate(2025, 2, 28));
    });

    test('parses ISO-8601 dates and rejects invalid calendar dates', () {
      expect(AppDate.parse('2026-03-15'), AppDate(2026, 3, 15));
      expect(AppDate.tryParse('2025-02-29'), isNull);
      expect(AppDate.tryParse('2024-02-29'), AppDate(2024, 2, 29));
      expect(AppDate.tryParse('not-a-date'), isNull);
      expect(AppDate(2026, 3, 5).toIso(), '2026-03-05');
    });
  });

  group('PopularityParser', () {
    test('parses plain integers and K/M/B shorthand to full integers', () {
      expect(PopularityParser.tryParse('1250000'), 1250000);
      expect(PopularityParser.tryParse('1,250,000'), 1250000);
      expect(PopularityParser.tryParse('1.25M'), 1250000);
      expect(PopularityParser.tryParse('500K'), 500000);
      expect(PopularityParser.tryParse('2.5k'), 2500);
      expect(PopularityParser.tryParse('1B'), 1000000000);
      expect(PopularityParser.tryParse('invalid'), isNull);
      expect(PopularityParser.formatFull(1250000), '1,250,000');
      expect(PopularityParser.formatCompact(1250000), '1.25M');
      expect(PopularityParser.formatCompact(500000), '500K');
    });
  });

  group('AppDatabase schema, foreign keys & constraints', () {
    late AppDatabase appDb;

    setUp(() async {
      appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
    });

    tearDown(() async {
      await appDb.close();
    });

    test('creates all 12 tables with PRAGMA foreign_keys ON', () async {
      final fkResult = await appDb.db.rawQuery('PRAGMA foreign_keys');
      expect(fkResult.first.values.first, 1);

      final tableRows = await appDb.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      );
      final tableNames = tableRows.map((r) => r['name'] as String).toSet();

      expect(
        tableNames,
        containsAll([
          DbTables.mobiles,
          DbTables.accounts,
          DbTables.ucCycles,
          DbTables.eventDefinitions,
          DbTables.accountEvents,
          DbTables.spinRecords,
          DbTables.rewardTransactions,
          DbTables.collectionTransactions,
          DbTables.sales,
          DbTables.financialTransactions,
          DbTables.notificationSettings,
          DbTables.appSettings,
        ]),
      );
    });

    test('enforces foreign keys and unique constraints', () async {
      // Rejects account with non-existent mobile_id
      await expectLater(
        () => appDb.db.insert(DbTables.accounts, {
          'mobile_id': 999,
          'sort_order': 0,
          'nickname': 'Orphan',
          'created_at': '2027-01-01',
        }),
        throwsA(isA<DatabaseException>()),
      );

      final mobileId = await appDb.db.insert(DbTables.mobiles, {
        'name': 'Mobile 1',
        'mobile_index': 1,
        'sort_order': 0,
        'created_at': '2027-01-01',
      });

      // Allows multiple NULL pubg_uid but rejects duplicate non-null pubg_uid
      await appDb.db.insert(DbTables.accounts, {
        'mobile_id': mobileId,
        'sort_order': 0,
        'nickname': 'Acc A',
        'pubg_uid': null,
        'created_at': '2027-01-01',
      });
      await appDb.db.insert(DbTables.accounts, {
        'mobile_id': mobileId,
        'sort_order': 1,
        'nickname': 'Acc B',
        'pubg_uid': null,
        'created_at': '2027-01-01',
      });
      await appDb.db.insert(DbTables.accounts, {
        'mobile_id': mobileId,
        'sort_order': 2,
        'nickname': 'Acc C',
        'pubg_uid': '5123456789',
        'created_at': '2027-01-01',
      });
      await expectLater(
        () => appDb.db.insert(DbTables.accounts, {
          'mobile_id': mobileId,
          'sort_order': 3,
          'nickname': 'Acc Duplicate UID',
          'pubg_uid': '5123456789',
          'created_at': '2027-01-01',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('SqliteSettingsRepository', () {
    late AppDatabase appDb;
    late SqliteSettingsRepository repo;

    setUp(() async {
      appDb = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
      repo = SqliteSettingsRepository(appDb);
    });

    tearDown(() async {
      await appDb.close();
    });

    test('loads exact Section 3 defaults and persists updates', () async {
      final loaded = await repo.loadSettings();
      expect(loaded.ucPurchaseQuantity, 60);
      expect(loaded.purchaseGiftBonusUc, 60);
      expect(loaded.returnBonusUc, 60);
      expect(loaded.defaultTotalPurchaseUc, 180);
      expect(loaded.returnInactiveDays, 7);
      expect(loaded.returnSafetyBufferDays, 1);
      expect(loaded.returnDurationDays, 20);
      expect(loaded.ultimateStartDay, 25);
      expect(loaded.spinsPerRound, 10);
      expect(loaded.round1FirstSpinAge, 16);
      expect(loaded.round2FirstSpinAge, 41);
      expect(loaded.ucCutoffAge, 60);
      expect(loaded.cardPopularityValue, 50000);
      expect(loaded.currency, 'PKR');
      expect(loaded.themeMode, ThemeMode.dark);
      expect(loaded.notificationToggles.length, 12);
      expect(loaded.notificationToggles.values.every((v) => v), isTrue);

      // Verify Section 2.8 reward defaults
      expect(
        loaded.rewardFor(1, 1),
        const RewardBundle(
          gems: 1,
          cards: 1,
          grenades: 1,
          molotovs: 1,
          materials: 1,
        ),
      );
      expect(
        loaded.rewardFor(1, 10),
        const RewardBundle(gems: 1, cards: 1, materials: 1),
      );
      expect(loaded.rewardFor(1, 5), RewardBundle.zero);
      expect(
        loaded.rewardFor(2, 1),
        const RewardBundle(gems: 1, cards: 1, materials: 1),
      );

      // Persist changes
      final modified = loaded.copyWith(
        currency: 'USD',
        themeMode: ThemeMode.light,
        ucCutoffAge: 65,
      );
      await repo.saveSettings(modified);
      await repo.setNotificationEnabled(NotificationType.missedSpin, false);

      final reloaded = await repo.loadSettings();
      expect(reloaded.currency, 'USD');
      expect(reloaded.themeMode, ThemeMode.light);
      expect(reloaded.ucCutoffAge, 65);
      expect(reloaded.notificationToggles[NotificationType.missedSpin], isFalse);

      // Reset to defaults
      final reset = await repo.resetToDefaults();
      expect(reset.currency, 'PKR');
      expect(reset.themeMode, ThemeMode.dark);
      expect(reset.ucCutoffAge, 60);
      expect(reset.notificationToggles[NotificationType.missedSpin], isTrue);
    });
  });

  group('App Shell & Settings UI smoke test', () {
    Future<void> settleWithDb(WidgetTester tester) async {
      for (int i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    testWidgets('renders bottom nav, opens drawer to Settings, toggles theme',
        (tester) async {
      final appDb = await tester.runAsync(
        () => AppDatabase.openInMemory(factory: databaseFactoryFfi),
      );
      expect(appDb, isNotNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(appDb!)],
          child: const PubgManagerApp(),
        ),
      );
      await settleWithDb(tester);

      // Verify all 5 bottom navigation destinations exist
      final navBar = find.byType(NavigationBar);
      expect(find.descendant(of: navBar, matching: find.text('Dashboard')), findsOneWidget);
      expect(find.descendant(of: navBar, matching: find.text('Mobiles')), findsOneWidget);
      expect(find.descendant(of: navBar, matching: find.text('Accounts')), findsOneWidget);
      expect(find.descendant(of: navBar, matching: find.text('Events')), findsOneWidget);
      expect(find.descendant(of: navBar, matching: find.text('Finance')), findsOneWidget);

      // Open drawer and navigate to Settings
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await settleWithDb(tester);

      expect(find.text('Appearance & Currency'), findsOneWidget);
      expect(find.text('UC Purchase Defaults'), findsOneWidget);

      // Toggle Dark Theme switch off (light theme)
      await tester.tap(find.byType(Switch).first);
      await settleWithDb(tester);

      final saved = await tester.runAsync(
        () => SqliteSettingsRepository(appDb).loadSettings(),
      );
      expect(saved!.themeMode, ThemeMode.light);

      await tester.runAsync(appDb.close);
    });
  });
}
