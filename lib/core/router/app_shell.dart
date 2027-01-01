import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../constants/app_constants.dart';

/// Root navigation shell with 5 bottom destinations (Dashboard, Mobiles,
/// Accounts, Events, Finance) and a navigation drawer for secondary modules
/// (Spins, Sales, Reports, Import/Export, Backup, Settings).
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppNavigationDrawer(),
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.smartphone_outlined),
            selectedIcon: Icon(Icons.smartphone),
            label: 'Mobiles',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Accounts',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event),
            label: 'Events',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Finance',
          ),
        ],
      ),
    );
  }
}

class AppNavigationDrawer extends StatelessWidget {
  const AppNavigationDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final location = GoRouterState.of(context).uri.toString();

    void navigate(String route) {
      Navigator.pop(context);
      context.push(route);
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(
                      Icons.sports_esports,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PUBG Manager',
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Offline Business Ledger',
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _DrawerItem(
              icon: Icons.casino_outlined,
              label: 'Spins',
              selected: location == AppRoutes.spins,
              onTap: () => navigate(AppRoutes.spins),
            ),
            _DrawerItem(
              icon: Icons.sell_outlined,
              label: 'Sales',
              selected: location == AppRoutes.sales,
              onTap: () => navigate(AppRoutes.sales),
            ),
            _DrawerItem(
              icon: Icons.bar_chart_outlined,
              label: 'Reports',
              selected: location == AppRoutes.reports,
              onTap: () => navigate(AppRoutes.reports),
            ),
            _DrawerItem(
              icon: Icons.import_export_outlined,
              label: 'Import / Export',
              selected: location == AppRoutes.importExport,
              onTap: () => navigate(AppRoutes.importExport),
            ),
            _DrawerItem(
              icon: Icons.backup_outlined,
              label: 'Backup & Restore',
              selected: location == AppRoutes.backup,
              onTap: () => navigate(AppRoutes.backup),
            ),
            const Divider(height: 16),
            _DrawerItem(
              icon: Icons.settings_outlined,
              label: 'Settings',
              selected: location == AppRoutes.settings,
              onTap: () => navigate(AppRoutes.settings),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      selected: selected,
      onTap: onTap,
    );
  }
}
