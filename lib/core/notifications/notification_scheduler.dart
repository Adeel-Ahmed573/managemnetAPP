import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../features/accounts/data/repositories/sqlite_account_repository.dart';
import '../../features/events/data/repositories/sqlite_event_repository.dart';
import '../../features/settings/domain/entities/app_settings.dart';
import '../../features/ultimate_spins/data/repositories/sqlite_spin_repository.dart';
import '../database/app_database.dart';
import '../utilities/app_date.dart';
import 'notification_planner.dart';

class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    required this.notificationsGranted,
    required this.exactAlarmGranted,
  });

  final bool notificationsGranted;
  final bool exactAlarmGranted;
}

/// Local offline notification scheduler using `flutter_local_notifications` + `timezone`.
class NotificationScheduler {
  NotificationScheduler([
    FlutterLocalNotificationsPlugin? plugin,
    this._planner = const NotificationPlanner(),
  ]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final NotificationPlanner _planner;
  bool _initialized = false;

  static const String _channelId = 'pubg_manager_reminders';
  static const String _channelName = 'PUBG Manager Reminders';
  static const String _channelDesc =
      'Offline daily reminders for spins, UC cutoff, Return, and Purchase Gift events';

  Future<void> initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidInit);
    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  /// Requests Android 13+ notification and exact-alarm permissions safely.
  Future<NotificationPermissionStatus> requestPermissions() async {
    if (kIsWeb) {
      return const NotificationPermissionStatus(
        notificationsGranted: false,
        exactAlarmGranted: false,
      );
    }

    final notifStatus = await Permission.notification.request();
    final alarmStatus = await Permission.scheduleExactAlarm.status;
    bool exactGranted = alarmStatus.isGranted;

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.requestNotificationsPermission();
      if (!exactGranted) {
        final granted = await androidPlugin.requestExactAlarmsPermission();
        exactGranted = granted ?? exactGranted;
      }
    }

    return NotificationPermissionStatus(
      notificationsGranted: notifStatus.isGranted,
      exactAlarmGranted: exactGranted,
    );
  }

  /// Recomputes and reschedules all upcoming local notifications using device local date.
  Future<int> rescheduleAll({
    required AppDatabase database,
    required AppSettings settings,
  }) async {
    await initialize();
    await _plugin.cancelAll();

    final today = AppDate.today();
    final accountRepo = SqliteAccountRepository(database);
    final eventRepo = SqliteEventRepository(database);
    final spinRepo = SqliteSpinRepository(database);

    final accounts = await accountRepo.queryAccounts(
      settings: settings,
      todayIso: today.toIso(),
      limit: 2000,
    );
    final snapshots = accounts
        .map(
          (a) => AccountCycleSnapshot(
            accountId: a.account.id,
            accountName: a.account.nickname,
            mobileName: a.mobileName,
            activePurchaseDate: a.activePurchaseDate,
          ),
        )
        .toList();

    final spins = await spinRepo.listSpins(settings: settings, today: today);
    final trackers =
        await eventRepo.listReturnTrackers(settings: settings, today: today);
    final priorities = await eventRepo.listPurchasePriorities(
      settings: settings,
      today: today,
    );
    final defs = await eventRepo.listEventDefinitions();

    final planned = _planner.planReminders(
      today: today,
      settings: settings,
      accounts: snapshots,
      activeSpins: spins,
      returnTrackers: trackers,
      purchasePriorities: priorities,
      eventDefinitions: defs,
    );

    final exactGranted = await Permission.scheduleExactAlarm.isGranted;
    final scheduleMode = exactGranted
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    final now = tz.TZDateTime.now(tz.local);
    int scheduledCount = 0;

    // Cap at 60 pending OS alarms to stay well within Android's alarm limits.
    for (final reminder in planned.take(60)) {
      var target = tz.TZDateTime(
        tz.local,
        reminder.fireDate.year,
        reminder.fireDate.month,
        reminder.fireDate.day,
        settings.reminderHour,
        settings.reminderMinute,
      );
      if (!target.isAfter(now)) {
        target = now.add(const Duration(minutes: 2));
      }

      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: target,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
      );
      scheduledCount++;
    }

    return scheduledCount;
  }
}
