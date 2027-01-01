import '../../../../core/services/date_engine.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';

enum ReturnEventStatus {
  notConfigured,
  waitingInactive,
  eligibleInGame,
  readyToActivate,
  active,
  expiringSoon,
  expired,
}

class ReturnEventEvaluation {
  const ReturnEventEvaluation({
    required this.status,
    required this.inGameActivationDate,
    required this.workingActivationDate,
    required this.activationDate,
    required this.expiryDate,
    required this.inactiveDaysElapsed,
    required this.daysUntilWorkingActivation,
    required this.daysRemainingActive,
  });

  final ReturnEventStatus status;

  /// Day after the 7th inactive day (in-game rule).
  final AppDate? inGameActivationDate;

  /// Working date = 1-day safety buffer after in-game rule.
  final AppDate? workingActivationDate;

  /// Effective activation date (keeps original calculated date if overridden).
  final ResolvedDate activationDate;

  /// Effective expiry date (activation day counts as day 1 of 20).
  final ResolvedDate expiryDate;

  final int? inactiveDaysElapsed;
  final int? daysUntilWorkingActivation;
  final int? daysRemainingActive;

  bool get isActive =>
      status == ReturnEventStatus.active ||
      status == ReturnEventStatus.expiringSoon;
}

/// Pure-Dart Return event calculator (Section 2.4).
///
/// Rules:
/// - App never assumes an account is inactive; requires [lastActiveDate] or an
///   explicit manual [actualActivationDate].
/// - Last active date is day 0; inactive days follow it.
/// - In-game activation = lastActiveDate + returnInactiveDays + 1.
/// - Working activation = lastActiveDate + returnInactiveDays + returnSafetyBufferDays + 1.
/// - Duration = returnDurationDays (default 20) where activation day is day 1,
///   so expiryDate = activationDate + (returnDurationDays - 1).
class ReturnEventService {
  const ReturnEventService([this._dateEngine = const DateEngine()]);

  final DateEngine _dateEngine;

  static const int expiringSoonThresholdDays = 3;

  ReturnEventEvaluation evaluate({
    required AppDate today,
    required AppSettings settings,
    AppDate? lastActiveDate,
    AppDate? actualActivationDate,
    AppDate? actualExpiryDate,
    ReturnEventStatus? overrideStatus,
    String? overrideReason,
  }) {
    final inGameActivation = lastActiveDate == null
        ? null
        : _dateEngine.addDays(
            lastActiveDate,
            settings.returnInactiveDays + 1,
          );

    final workingActivation = lastActiveDate == null
        ? null
        : _dateEngine.addDays(
            lastActiveDate,
            settings.returnInactiveDays + settings.returnSafetyBufferDays + 1,
          );

    final resolvedActivation = _dateEngine.resolve(
      calculatedDate: workingActivation,
      overrideDate: actualActivationDate,
      overrideReason: overrideReason,
    );

    final effectiveActivation = resolvedActivation.effectiveDate;
    final calculatedExpiry = effectiveActivation == null
        ? null
        : _dateEngine.addDays(
            effectiveActivation,
            settings.returnDurationDays - 1,
          );

    final resolvedExpiry = _dateEngine.resolve(
      calculatedDate: calculatedExpiry,
      overrideDate: actualExpiryDate,
      overrideReason: overrideReason,
    );

    if (lastActiveDate == null &&
        actualActivationDate == null &&
        overrideStatus == null) {
      return ReturnEventEvaluation(
        status: ReturnEventStatus.notConfigured,
        inGameActivationDate: null,
        workingActivationDate: null,
        activationDate: resolvedActivation,
        expiryDate: resolvedExpiry,
        inactiveDaysElapsed: null,
        daysUntilWorkingActivation: null,
        daysRemainingActive: null,
      );
    }

    final inactiveElapsed = lastActiveDate == null
        ? null
        : _dateEngine.diffDays(lastActiveDate, today);

    final daysUntilWorking = workingActivation == null
        ? null
        : _dateEngine.diffDays(today, workingActivation);

    final effectiveExpiry = resolvedExpiry.effectiveDate;
    final daysRemaining = effectiveExpiry == null
        ? null
        : _dateEngine.inclusiveDays(today, effectiveExpiry);

    ReturnEventStatus computedStatus;
    if (actualActivationDate != null) {
      // User confirmed actual activation date.
      if (effectiveExpiry != null && today.isAfter(effectiveExpiry)) {
        computedStatus = ReturnEventStatus.expired;
      } else if (today.isBefore(actualActivationDate)) {
        computedStatus = ReturnEventStatus.waitingInactive;
      } else if (daysRemaining != null &&
          daysRemaining <= expiringSoonThresholdDays) {
        computedStatus = ReturnEventStatus.expiringSoon;
      } else {
        computedStatus = ReturnEventStatus.active;
      }
    } else if (workingActivation != null && inGameActivation != null) {
      if (today.isBefore(inGameActivation)) {
        computedStatus = ReturnEventStatus.waitingInactive;
      } else if (today.isBefore(workingActivation)) {
        computedStatus = ReturnEventStatus.eligibleInGame;
      } else {
        computedStatus = ReturnEventStatus.readyToActivate;
      }
    } else {
      computedStatus = ReturnEventStatus.notConfigured;
    }

    return ReturnEventEvaluation(
      status: overrideStatus ?? computedStatus,
      inGameActivationDate: inGameActivation,
      workingActivationDate: workingActivation,
      activationDate: resolvedActivation,
      expiryDate: resolvedExpiry,
      inactiveDaysElapsed: inactiveElapsed,
      daysUntilWorkingActivation: daysUntilWorking,
      daysRemainingActive: daysRemaining,
    );
  }
}
