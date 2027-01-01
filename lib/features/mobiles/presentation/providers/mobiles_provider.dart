import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/utilities/app_date.dart';
import '../../data/repositories/sqlite_mobile_repository.dart';
import '../../domain/entities/mobile_device.dart';
import '../../domain/repositories/mobile_repository.dart';

final mobileRepositoryProvider = Provider<MobileRepository>((ref) {
  return SqliteMobileRepository(ref.watch(appDatabaseProvider));
});

/// Bump this counter whenever data changes across mobiles, accounts, cycles,
/// spins, collections, sales, or finance so SQL-aggregated providers refresh.
class DataRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevisionNotifier, int>(
  DataRevisionNotifier.new,
);

final mobilesListProvider = FutureProvider<List<MobileDevice>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(mobileRepositoryProvider).listMobiles();
});

final mobileSummariesProvider = FutureProvider<List<MobileSummary>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(mobileRepositoryProvider).listMobileSummaries(
        todayIso: AppDate.today().toIso(),
      );
});
