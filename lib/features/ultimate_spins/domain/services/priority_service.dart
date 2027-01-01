import '../../../events/domain/services/purchase_gift_service.dart';
import '../../../events/domain/services/return_event_service.dart';
import '../../../settings/domain/entities/app_settings.dart';

enum SpinTaskStatus {
  upcoming,
  ready,
  completed,
  missed,
  skipped,
}

class SpinPriorityInput {
  const SpinPriorityInput({
    required this.ucAge,
    required this.spinStatus,
    required this.hasExpectedReward,
    required this.ultimateAvailable,
    this.daysUntilUltimateEnd,
    this.returnStatus = ReturnEventStatus.notConfigured,
    this.purchaseGiftStatus = PurchaseGiftStatus.notConfigured,
  });

  final int? ucAge;
  final SpinTaskStatus spinStatus;
  final bool hasExpectedReward;
  final bool ultimateAvailable;
  final int? daysUntilUltimateEnd;
  final ReturnEventStatus returnStatus;
  final PurchaseGiftStatus purchaseGiftStatus;
}

class SpinPriorityResult {
  const SpinPriorityResult({
    required this.score,
    required this.eligibleForPriorityList,
    required this.reasons,
  });

  final int score;
  final bool eligibleForPriorityList;
  final List<String> reasons;
}

/// Pure-Dart spin priority scoring service (Section 5.7).
///
/// Rules:
/// - Completed/skipped spins are never prioritised.
/// - Accounts at or past the 60-day UC cutoff leave the priority spin list.
/// - UC age 41–59 (41-day tier) scores highest, followed by 16–40.
/// - Boosts score for Ultimate availability/expiry, Return/Gift status, and reward spins.
class PriorityService {
  const PriorityService();

  SpinPriorityResult score(SpinPriorityInput input, AppSettings settings) {
    if (input.spinStatus == SpinTaskStatus.completed ||
        input.spinStatus == SpinTaskStatus.skipped) {
      return const SpinPriorityResult(
        score: 0,
        eligibleForPriorityList: false,
        reasons: ['Spin already completed or skipped'],
      );
    }

    final age = input.ucAge;
    if (age == null) {
      return const SpinPriorityResult(
        score: 0,
        eligibleForPriorityList: false,
        reasons: ['UC purchase date not configured'],
      );
    }

    if (age >= settings.ucCutoffAge) {
      return const SpinPriorityResult(
        score: 0,
        eligibleForPriorityList: false,
        reasons: ['UC age reached cutoff — reload required'],
      );
    }

    int total = 0;
    final reasons = <String>[];

    // 1. UC age weight (41–59 highest)
    if (age >= settings.round2FirstSpinAge) {
      total += 100;
      reasons.add('41-day tier (UC age $age)');
    } else if (age >= settings.round1FirstSpinAge) {
      total += 60;
      reasons.add('16-day tier (UC age $age)');
    } else {
      total += 10;
    }

    // 2. Spin readiness
    if (input.spinStatus == SpinTaskStatus.ready) {
      total += 50;
      reasons.add('Spin ready today');
    } else if (input.spinStatus == SpinTaskStatus.missed) {
      total += 40;
      reasons.add('Missed spin pending');
    }

    // 3. Ultimate availability & expiry urgency
    if (input.ultimateAvailable) {
      total += 30;
      reasons.add('Ultimate event active');
      final daysLeft = input.daysUntilUltimateEnd;
      if (daysLeft != null && daysLeft <= 3) {
        total += 25;
        reasons.add('Ultimate ending soon ($daysLeft d)');
      }
    }

    // 4. Return & Purchase Gift status
    if (input.returnStatus == ReturnEventStatus.expiringSoon) {
      total += 25;
      reasons.add('Return expiring soon');
    } else if (input.returnStatus == ReturnEventStatus.active) {
      total += 15;
      reasons.add('Return active');
    }

    if (input.purchaseGiftStatus == PurchaseGiftStatus.endingSoon) {
      total += 20;
      reasons.add('Purchase Gift ending soon');
    } else if (input.purchaseGiftStatus == PurchaseGiftStatus.active) {
      total += 10;
      reasons.add('Purchase Gift active');
    }

    // 5. Reward-bearing spin (Spin 1 or Spin 10, etc.)
    if (input.hasExpectedReward) {
      total += 25;
      reasons.add('Reward spin');
    }

    return SpinPriorityResult(
      score: total,
      eligibleForPriorityList: true,
      reasons: reasons,
    );
  }
}
