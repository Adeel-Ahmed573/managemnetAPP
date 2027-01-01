import '../../../settings/domain/entities/app_settings.dart';
import '../entities/uc_cycle.dart';

abstract class UcCycleRepository {
  Future<UcCycle> recordUcPurchase(
    UcPurchaseRequest request, {
    required AppSettings settings,
  });

  Future<List<UcCycle>> listCyclesForAccount(int accountId);

  Future<UcCycle?> getActiveCycleForAccount(int accountId);

  Future<void> updateCycleStatus(int cycleId, String status);
}
