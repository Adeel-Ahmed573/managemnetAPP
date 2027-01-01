import '../entities/mobile_device.dart';

abstract class MobileRepository {
  Future<List<MobileDevice>> listMobiles();
  Future<List<MobileSummary>> listMobileSummaries({required String todayIso});
  Future<MobileDevice?> getMobileById(int id);
  Future<MobileDevice> createMobile(String name);
  Future<void> renameMobile(int id, String newName);

  /// Deletes a mobile. If it still owns accounts, either [moveAccountsToMobileId]
  /// must be provided or [deleteOwnedAccounts] must be explicitly `true`.
  Future<void> deleteMobile(
    int id, {
    int? moveAccountsToMobileId,
    bool deleteOwnedAccounts = false,
  });
}
