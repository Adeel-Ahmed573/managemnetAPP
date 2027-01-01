import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/app.dart';
import 'package:pubg_app/core/database/app_database.dart';
import 'package:pubg_app/core/database/database_provider.dart';
import 'package:pubg_app/features/accounts/data/repositories/sqlite_account_repository.dart';
import 'package:pubg_app/features/accounts/domain/entities/account.dart';
import 'package:pubg_app/features/mobiles/data/repositories/sqlite_mobile_repository.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (int i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('tapping Mobile -> Account and Accounts tab -> Account renders without stuck spinner',
      (tester) async {
    final appDb = await tester.runAsync(() async {
      final db = await AppDatabase.openInMemory(factory: databaseFactoryFfi);
      final mobile = await SqliteMobileRepository(db).createMobile('Mobile 1');
      await SqliteAccountRepository(db).createAccount(
        AccountDraft(
          mobileId: mobile.id,
          nickname: 'Pro Player',
          accountNumber: '101',
          pubgUid: '5123456789',
          level: 45,
          openingCards: 4,
          openingGems: 2,
        ),
        settings: AppSettings.defaults(),
      );
      return db;
    });

    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [appDatabaseProvider.overrideWithValue(appDb!)],
        child: const PubgManagerApp(),
      ),
    );
    await settle(tester);

    // Visit Finance & Events tabs too so all IndexedStack FABs are mounted
    final navBar = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: navBar, matching: find.text('Finance')));
    await settle(tester);
    await tester.tap(find.descendant(of: navBar, matching: find.text('Events')));
    await settle(tester);

    // 1. Go to Mobiles tab -> tap Mobile 1 -> tap Pro Player
    await tester.tap(find.descendant(of: navBar, matching: find.text('Mobiles')));
    await settle(tester);
    expect(find.text('Mobile 1'), findsOneWidget);

    await tester.tap(find.text('Mobile 1'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Pro Player'), findsOneWidget);

    await tester.tap(find.text('Pro Player'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('UC & Info'), findsOneWidget);
    expect(find.text('Collections & Cards'), findsOneWidget);

    // Tap through tabs
    await tester.tap(find.text('Collections & Cards'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('4 cards'), findsOneWidget);

    await tester.tap(find.text('Spins'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Events'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Finance'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Back twice to root, then tap Accounts tab -> tap Pro Player
    await tester.pageBack();
    await settle(tester);
    await tester.pageBack();
    await settle(tester);

    await tester.tap(find.descendant(of: navBar, matching: find.text('Accounts')));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Pro Player'), findsOneWidget);

    await tester.tap(find.text('Pro Player'));
    await settle(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('UC & Info'), findsOneWidget);

    await tester.runAsync(appDb.close);
  });
}
