import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/database_provider.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/repositories/sqlite_spin_repository.dart';
import '../../domain/entities/spin_models.dart';
import '../../domain/repositories/spin_repository.dart';
import '../../domain/services/priority_service.dart';

final spinRepositoryProvider = Provider<SpinRepository>((ref) {
  return SqliteSpinRepository(ref.watch(appDatabaseProvider));
});

final spinsByStatusProvider =
    FutureProvider.family<List<SpinTaskItem>, SpinTaskStatus?>(
  (ref, status) async {
    ref.watch(dataRevisionProvider);
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();
    return ref.watch(spinRepositoryProvider).listSpins(
          settings: settings,
          today: AppDate.today(),
          statusFilter: status,
        );
  },
);

final accountSpinsProvider =
    FutureProvider.family<List<SpinTaskItem>, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
  return ref.watch(spinRepositoryProvider).listSpins(
        settings: settings,
        today: AppDate.today(),
        accountId: accountId,
      );
});
