import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../l10n/generated/app_localizations.dart';
import '../providers/notification_provider.dart';
import '../theme/app_colors.dart';
import 'upload_tray.dart';
import 'support_fab.dart';

/// One bottom-nav tab within a [RoleShell]. `label` is resolved against the
/// current [AppLocalizations] at build time (not stored as a plain string)
/// so the tab switches language along with the rest of the app instead of
/// staying fixed in whatever language it was first built in.
class ShellDestination {
  final String route;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;

  const ShellDestination({required this.route, required this.icon, required this.label});
}

/// Shared scaffold for the Center Admin / Technician / Radiologist sections:
/// bottom nav, notification bell with unread badge, and the persistent
/// upload tray above the nav bar.
class RoleShell extends ConsumerWidget {
  final Widget child;
  final String currentRoute;
  final List<ShellDestination> destinations;
  final String title;
  final List<Widget>? extraActions;

  const RoleShell({
    super.key,
    required this.child,
    required this.currentRoute,
    required this.destinations,
    required this.title,
    this.extraActions,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final unread = ref.watch(notificationProvider).unreadCount;
    final currentIndex = destinations.indexWhere((d) => d.route == currentRoute);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(title),
        actions: [
          ...?extraActions,
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: () => context.push('/notifications'),
              ),
              if (unread > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: child),
            const UploadTray(),
          ],
        ),
      ),
      floatingActionButton: const SupportFab(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex < 0 ? 0 : currentIndex,
        items: [
          for (final d in destinations)
            BottomNavigationBarItem(icon: Icon(d.icon), label: d.label(l10n)),
        ],
        onTap: (index) => context.go(destinations[index].route),
      ),
    );
  }
}
