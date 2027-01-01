import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../entities/spin_models.dart';
import '../services/priority_service.dart';

abstract class SpinRepository {
  Future<List<SpinTaskItem>> listSpins({
    required AppSettings settings,
    required AppDate today,
    SpinTaskStatus? statusFilter,
    int? accountId,
    int? cycleId,
  });

  /// Completes a spin with confirmed [actualReward] in one atomic DB transaction:
  /// blocks duplicates, saves `actual` reward row, updates spin status, and
  /// writes confirmed rewards to `collection_transactions`.
  Future<void> completeSpin({
    required int spinId,
    required RewardBundle actualReward,
    required AppDate completedDate,
    String? notes,
  });

  /// Manually overrides a spin's date with a reason while preserving `calculated_date`.
  Future<void> overrideSpinDate({
    required int spinId,
    required AppDate newDate,
    required String reason,
  });

  Future<void> markSpinSkipped(int spinId, {String? notes});
}
