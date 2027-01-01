import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../services/priority_service.dart';

class SpinTaskItem {
  const SpinTaskItem({
    required this.spinId,
    required this.cycleId,
    required this.accountId,
    required this.accountNickname,
    required this.mobileName,
    required this.purchaseDate,
    required this.ucAge,
    required this.round,
    required this.spinNumber,
    required this.calculatedDate,
    this.actualDate,
    this.overrideReason,
    this.notes,
    required this.storedStatus,
    required this.effectiveStatus,
    required this.expectedReward,
    this.actualReward,
    required this.outsideUltimateWindow,
    required this.priority,
  });

  final int spinId;
  final int cycleId;
  final int accountId;
  final String accountNickname;
  final String mobileName;
  final AppDate purchaseDate;
  final int ucAge;
  final int round;
  final int spinNumber;
  final AppDate calculatedDate;
  final AppDate? actualDate;
  final String? overrideReason;
  final String? notes;
  final String storedStatus;
  final SpinTaskStatus effectiveStatus;
  final RewardBundle expectedReward;
  final RewardBundle? actualReward;
  final bool outsideUltimateWindow;
  final SpinPriorityResult priority;

  AppDate get effectiveDate => actualDate ?? calculatedDate;

  bool get isOverridden => actualDate != null && actualDate != calculatedDate;
}
