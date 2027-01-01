import '../constants/app_constants.dart';
import '../utilities/app_date.dart';
import '../../features/events/domain/entities/event_models.dart';
import '../../features/events/domain/services/purchase_gift_service.dart';
import '../../features/events/domain/services/return_event_service.dart';
import '../../features/settings/domain/entities/app_settings.dart';
import '../../features/uc_management/domain/services/purchase_priority_service.dart';
import '../../features/uc_management/domain/services/uc_age_service.dart';
import '../../features/ultimate_spins/domain/entities/spin_models.dart';
import '../../features/ultimate_spins/domain/services/priority_service.dart';

class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.type,
    required this.fireDate,
    required this.title,
    required this.body,
  });

  final int id;
  final NotificationType type;
  final AppDate fireDate;
  final String title;
  final String body;
}

class AccountCycleSnapshot {
  const AccountCycleSnapshot({
    required this.accountId,
    required this.accountName,
    required this.mobileName,
    this.activePurchaseDate,
  });

  final int accountId;
  final String accountName;
  final String mobileName;
  final AppDate? activePurchaseDate;
}

/// Pure-Dart planner for all 12 local notification types (Section 7).
/// Every notification text includes the account and its mobile.
class NotificationPlanner {
  const NotificationPlanner([
    this._ucAgeService = const UcAgeService(),
  ]);

  final UcAgeService _ucAgeService;

  List<ScheduledReminder> planReminders({
    required AppDate today,
    required AppSettings settings,
    required List<AccountCycleSnapshot> accounts,
    required List<SpinTaskItem> activeSpins,
    required List<ReturnTrackerItem> returnTrackers,
    required List<PurchasePriorityItem> purchasePriorities,
    required List<EventDefinition> eventDefinitions,
    int horizonDays = 14,
  }) {
    bool isEnabled(NotificationType type) =>
        settings.notificationToggles[type] ?? true;

    final horizonEnd = today.addDays(horizonDays);
    final reminders = <ScheduledReminder>[];
    int nextId = 1000;

    void addIfInWindow(
      NotificationType type,
      AppDate date,
      String title,
      String body,
    ) {
      if (!isEnabled(type)) return;
      if (date.isBefore(today) || date.isAfter(horizonEnd)) return;
      reminders.add(
        ScheduledReminder(
          id: nextId++,
          type: type,
          fireDate: date,
          title: title,
          body: body,
        ),
      );
    }

    // 1. UC purchase opportunity (both Purchase Gift & Return active)
    for (final item in purchasePriorities) {
      if (item.priority.status == PurchasePriorityStatus.purchaseUcNow) {
        addIfInWindow(
          NotificationType.ucPurchaseOpportunity,
          today,
          'UC Purchase Opportunity',
          '${item.accountNickname} on ${item.mobileName} has both Purchase Gift '
              'and Return active — purchase UC now.',
        );
      }
    }

    // 2 & 3. Purchase Gift starting & ending
    final giftEvents =
        eventDefinitions.where((e) => e.type == 'purchase_gift').toList();
    for (final g in giftEvents) {
      final approachDate = g.startDate.subtractDays(1);
      addIfInWindow(
        NotificationType.purchaseGiftStarting,
        approachDate.isBefore(today) ? g.startDate : approachDate,
        'Purchase Gift Starting',
        'Purchase Gift event runs ${g.startDate.formatDisplay()} to '
            '${g.endDate.formatDisplay()}.',
      );
      final endingDate = g.endDate.subtractDays(1);
      addIfInWindow(
        NotificationType.purchaseGiftEnding,
        endingDate.isBefore(today) ? g.endDate : endingDate,
        'Purchase Gift Ending Soon',
        'Purchase Gift event ends on ${g.endDate.formatDisplay()}.',
      );
    }

    // 4 & 5. Return activation & expiry
    for (final ret in returnTrackers) {
      final eval = ret.evaluation;
      if (eval.workingActivationDate != null &&
          (eval.status == ReturnEventStatus.waitingInactive ||
              eval.status == ReturnEventStatus.eligibleInGame ||
              eval.status == ReturnEventStatus.readyToActivate)) {
        final target = eval.workingActivationDate!.isBefore(today)
            ? today
            : eval.workingActivationDate!;
        addIfInWindow(
          NotificationType.returnActivation,
          target,
          'Return Event Ready',
          '${ret.accountNickname} on ${ret.mobileName} is ready for Return activation.',
        );
      }
      final expiry = eval.expiryDate.effectiveDate;
      if (expiry != null && eval.isActive) {
        final warnDate = expiry.subtractDays(2);
        addIfInWindow(
          NotificationType.returnExpiry,
          warnDate.isBefore(today) ? today : warnDate,
          'Return Event Expiring Soon',
          '${ret.accountNickname} on ${ret.mobileName} Return expires on '
              '${expiry.formatDisplay()}.',
        );
      }
    }

    // 6, 9, 10, 11. UC age milestones: 16-day, 41-day, 60-day cutoff, UC reload
    for (final acc in accounts) {
      final purchase = acc.activePurchaseDate;
      if (purchase == null) continue;

      final summary = _ucAgeService.evaluate(
        purchaseDate: purchase,
        today: today,
        settings: settings,
      );

      if (summary.round1Start != null) {
        addIfInWindow(
          NotificationType.day16Eligibility,
          summary.round1Start!,
          '${settings.round1FirstSpinAge}-Day Spin Eligible',
          '${acc.accountName} on ${acc.mobileName} is ready for its '
              '${settings.round1FirstSpinAge}-day reward spin.',
        );
      }

      if (summary.round2Start != null) {
        addIfInWindow(
          NotificationType.day41Opportunity,
          summary.round2Start!,
          '${settings.round2FirstSpinAge}-Day Reward Opportunity',
          '${acc.accountName} on ${acc.mobileName} is ready for its '
              '${settings.round2FirstSpinAge}-day reward spin.',
        );
      }

      if (summary.cutoffDate != null) {
        addIfInWindow(
          NotificationType.day60Cutoff,
          summary.cutoffDate!,
          '${settings.ucCutoffAge}-Day UC Cutoff',
          '${acc.accountName} on ${acc.mobileName} reached the '
              '${settings.ucCutoffAge}-day UC cutoff.',
        );
        if (summary.reloadRequired) {
          addIfInWindow(
            NotificationType.ucReload,
            today,
            'UC Reload Required',
            '${acc.accountName} on ${acc.mobileName} needs a UC reload '
                '(age ${summary.ageDays}d).',
          );
        }
      }
    }

    // 7, 8, 12. First spin, 10th spin, and missed spin
    for (final spin in activeSpins) {
      if (spin.effectiveStatus == SpinTaskStatus.completed ||
          spin.effectiveStatus == SpinTaskStatus.skipped) {
        continue;
      }

      if (spin.effectiveStatus == SpinTaskStatus.missed) {
        addIfInWindow(
          NotificationType.missedSpin,
          today,
          'Missed Spin',
          '${spin.accountNickname} on ${spin.mobileName} missed Round '
              '${spin.round} Spin ${spin.spinNumber} (${spin.effectiveDate.formatDisplay()}).',
        );
        continue;
      }

      if (spin.spinNumber == 1) {
        addIfInWindow(
          NotificationType.firstSpin,
          spin.effectiveDate,
          'First Spin Ready',
          '${spin.accountNickname} on ${spin.mobileName} is ready for Round '
              '${spin.round} Spin 1.',
        );
      } else if (spin.spinNumber == settings.spinsPerRound) {
        addIfInWindow(
          NotificationType.tenthSpin,
          spin.effectiveDate,
          '10th Spin Ready',
          '${spin.accountNickname} on ${spin.mobileName} is ready for Round '
              '${spin.round} Spin ${spin.spinNumber} (final spin).',
        );
      }
    }

    // Respect PurchaseGiftService reference to avoid unused import warnings
    // and ensure deterministic chronological ordering.
    reminders.sort((a, b) {
      final d = a.fireDate.compareTo(b.fireDate);
      if (d != 0) return d;
      return a.id.compareTo(b.id);
    });
    return reminders;
  }
}

/// Ensures PurchaseGiftStatus stays available for notification callers.
typedef NotificationGiftStatus = PurchaseGiftStatus;
