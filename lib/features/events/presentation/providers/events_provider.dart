import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../uc_management/data/repositories/sqlite_uc_cycle_repository.dart';
import '../../../uc_management/domain/entities/uc_cycle.dart';
import '../../../uc_management/domain/repositories/uc_cycle_repository.dart';
import '../../data/repositories/sqlite_event_repository.dart';
import '../../domain/entities/event_models.dart';
import '../../domain/repositories/event_repository.dart';

final ucCycleRepositoryProvider = Provider<UcCycleRepository>((ref) {
  return SqliteUcCycleRepository(ref.watch(appDatabaseProvider));
});

final eventRepositoryProvider = Provider<EventRepository>((ref) {
  return SqliteEventRepository(ref.watch(appDatabaseProvider));
});

final eventDefinitionsProvider =
    FutureProvider<List<EventDefinition>>((ref) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(eventRepositoryProvider).listEventDefinitions();
});

final returnTrackersProvider =
    FutureProvider<List<ReturnTrackerItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
  return ref.watch(eventRepositoryProvider).listReturnTrackers(
        settings: settings,
        today: AppDate.today(),
      );
});

final purchasePrioritiesProvider =
    FutureProvider<List<PurchasePriorityItem>>((ref) async {
  ref.watch(dataRevisionProvider);
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
  return ref.watch(eventRepositoryProvider).listPurchasePriorities(
        settings: settings,
        today: AppDate.today(),
      );
});

final accountUcCyclesProvider =
    FutureProvider.family<List<UcCycle>, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(ucCycleRepositoryProvider).listCyclesForAccount(accountId);
});
