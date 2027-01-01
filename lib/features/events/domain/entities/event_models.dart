import '../../../../core/utilities/app_date.dart';
import '../services/purchase_gift_service.dart';
import '../services/return_event_service.dart';
import '../../../uc_management/domain/services/purchase_priority_service.dart';

class EventDefinition {
  const EventDefinition({
    required this.id,
    required this.type,
    required this.startDate,
    required this.endDate,
    this.note,
    required this.createdAt,
  });

  final int id;

  /// `'purchase_gift'` or `'ultimate'`
  final String type;
  final AppDate startDate;
  final AppDate endDate;
  final String? note;
  final String createdAt;

  EventWindow toWindow() => EventWindow(
        id: id,
        startDate: startDate,
        endDate: endDate,
        note: note,
      );

  factory EventDefinition.fromMap(Map<String, Object?> map) {
    return EventDefinition(
      id: map['id'] as int,
      type: map['type'] as String,
      startDate: AppDate.parse(map['start_date'] as String),
      endDate: AppDate.parse(map['end_date'] as String),
      note: map['note'] as String?,
      createdAt: map['created_at'] as String,
    );
  }
}

class AccountReturnRecord {
  const AccountReturnRecord({
    required this.id,
    required this.accountId,
    this.lastActiveDate,
    this.activationDate,
    this.expiryDate,
    required this.status,
    this.overrideReason,
    this.originalCalculatedDate,
  });

  final int id;
  final int accountId;
  final AppDate? lastActiveDate;
  final AppDate? activationDate;
  final AppDate? expiryDate;
  final String status;
  final String? overrideReason;
  final AppDate? originalCalculatedDate;

  factory AccountReturnRecord.fromMap(Map<String, Object?> map) {
    return AccountReturnRecord(
      id: map['id'] as int,
      accountId: map['account_id'] as int,
      lastActiveDate: AppDate.tryParse(map['last_active_date'] as String?),
      activationDate: AppDate.tryParse(map['activation_date'] as String?),
      expiryDate: AppDate.tryParse(map['expiry_date'] as String?),
      status: (map['status'] as String?) ?? 'not_configured',
      overrideReason: map['override_reason'] as String?,
      originalCalculatedDate:
          AppDate.tryParse(map['original_calculated_date'] as String?),
    );
  }
}

class ReturnTrackerItem {
  const ReturnTrackerItem({
    required this.accountId,
    required this.accountNickname,
    required this.mobileName,
    this.record,
    required this.evaluation,
  });

  final int accountId;
  final String accountNickname;
  final String mobileName;
  final AccountReturnRecord? record;
  final ReturnEventEvaluation evaluation;
}

class PurchasePriorityItem {
  const PurchasePriorityItem({
    required this.accountId,
    required this.accountNickname,
    required this.mobileName,
    required this.purchaseGift,
    required this.returnEvent,
    required this.priority,
  });

  final int accountId;
  final String accountNickname;
  final String mobileName;
  final PurchaseGiftEvaluation purchaseGift;
  final ReturnEventEvaluation returnEvent;
  final PurchasePriorityResult priority;
}
