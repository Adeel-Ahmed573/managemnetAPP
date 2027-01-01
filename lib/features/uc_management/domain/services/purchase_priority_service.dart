import '../../../events/domain/services/purchase_gift_service.dart';
import '../../../events/domain/services/return_event_service.dart';

enum PurchasePriorityStatus {
  purchaseUcNow('Purchase UC now'),
  returnExpiringSoon('Return expiring soon'),
  purchaseGiftEndingSoon('Purchase Gift ending soon'),
  purchaseGiftAvailable('Purchase Gift available'),
  returnAvailable('Return available'),
  alreadyReceived('Already received'),
  notEligibleYet('Not eligible yet');

  const PurchasePriorityStatus(this.label);
  final String label;
}

class PurchasePriorityResult {
  const PurchasePriorityResult({
    required this.status,
    required this.rank,
  });

  final PurchasePriorityStatus status;

  /// Higher rank = more urgent to purchase UC.
  final int rank;
}

/// Pure-Dart UC purchase priority classifier (Section 2.6).
/// Both Purchase Gift and Return active -> "Purchase UC now".
class PurchasePriorityService {
  const PurchasePriorityService();

  PurchasePriorityResult evaluate({
    required PurchaseGiftEvaluation purchaseGift,
    required ReturnEventEvaluation returnEvent,
  }) {
    final giftAvailable = purchaseGift.isAvailable;
    final returnActive = returnEvent.isActive;

    if (giftAvailable && returnActive) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.purchaseUcNow,
        rank: 100,
      );
    }

    if (returnEvent.status == ReturnEventStatus.expiringSoon) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.returnExpiringSoon,
        rank: 80,
      );
    }

    if (purchaseGift.status == PurchaseGiftStatus.endingSoon) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.purchaseGiftEndingSoon,
        rank: 75,
      );
    }

    if (purchaseGift.status == PurchaseGiftStatus.active) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.purchaseGiftAvailable,
        rank: 60,
      );
    }

    if (returnEvent.status == ReturnEventStatus.active) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.returnAvailable,
        rank: 55,
      );
    }

    if (purchaseGift.status == PurchaseGiftStatus.alreadyReceived) {
      return const PurchasePriorityResult(
        status: PurchasePriorityStatus.alreadyReceived,
        rank: 20,
      );
    }

    return const PurchasePriorityResult(
      status: PurchasePriorityStatus.notEligibleYet,
      rank: 0,
    );
  }
}
