import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/accounts/presentation/screens/account_detail_screen.dart';
import '../../features/accounts/presentation/screens/accounts_screen.dart';
import '../../features/accounts/presentation/screens/add_edit_account_screen.dart';
import '../../features/accounts/presentation/screens/bulk_add_accounts_screen.dart';
import '../../features/accounts/presentation/screens/import_export_screen.dart';
import '../../features/backup/presentation/screens/backup_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/events/presentation/screens/events_screen.dart';
import '../../features/finance/presentation/screens/finance_screen.dart';
import '../../features/mobiles/presentation/screens/mobile_detail_screen.dart';
import '../../features/mobiles/presentation/screens/mobiles_screen.dart';
import '../../features/reports/presentation/screens/reports_screen.dart';
import '../../features/sales/presentation/screens/sales_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/ultimate_spins/presentation/screens/spins_screen.dart';
import '../constants/app_constants.dart';
import 'app_shell.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.dashboard,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.dashboard,
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.mobiles,
                builder: (context, state) => const MobilesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.accounts,
                builder: (context, state) => const AccountsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.events,
                builder: (context, state) => const EventsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.finance,
                builder: (context, state) => const FinanceScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/mobiles/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return MobileDetailScreen(mobileId: id);
        },
      ),
      GoRoute(
        path: '/accounts/new',
        builder: (context, state) {
          final mobileId =
              int.tryParse(state.uri.queryParameters['mobileId'] ?? '');
          return AddEditAccountScreen(initialMobileId: mobileId);
        },
      ),
      GoRoute(
        path: '/accounts/bulk',
        builder: (context, state) {
          final mobileId =
              int.tryParse(state.uri.queryParameters['mobileId'] ?? '');
          return BulkAddAccountsScreen(initialMobileId: mobileId);
        },
      ),
      GoRoute(
        path: '/accounts/:id',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return AccountDetailScreen(accountId: id);
        },
      ),
      GoRoute(
        path: '/accounts/:id/edit',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['id']!);
          return AddEditAccountScreen(accountId: id);
        },
      ),
      GoRoute(
        path: AppRoutes.spins,
        builder: (context, state) => const SpinsScreen(),
      ),
      GoRoute(
        path: AppRoutes.sales,
        builder: (context, state) => const SalesScreen(),
      ),
      GoRoute(
        path: AppRoutes.reports,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: AppRoutes.importExport,
        builder: (context, state) {
          final mobileId =
              int.tryParse(state.uri.queryParameters['mobileId'] ?? '');
          return ImportExportScreen(initialMobileId: mobileId);
        },
      ),
      GoRoute(
        path: AppRoutes.backup,
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
});
