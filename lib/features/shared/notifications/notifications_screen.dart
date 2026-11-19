import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/notification.dart';
import '../../../core/providers/notification_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Full in-app notification feed (backed by [notificationProvider]), with
/// per-item and mark-all-read actions.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(notificationProvider);
    final notifier = ref.read(notificationProvider.notifier);
    final items = _unreadOnly ? state.items.where((n) => !n.isRead).toList() : state.items;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.notifications_title),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: notifier.markAllRead,
              child: Text(l10n.notifications_markAllRead),
            ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 0),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n.common_all),
                  selected: !_unreadOnly,
                  onSelected: (_) => setState(() => _unreadOnly = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n.notifications_unread),
                  selected: _unreadOnly,
                  onSelected: (_) => setState(() => _unreadOnly = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: state.loading && state.items.isEmpty
                ? const LoadingShimmerList()
                : state.error != null && state.items.isEmpty
                    ? ErrorView(message: state.error!, onRetry: notifier.refresh)
                    : RefreshIndicator(
                        onRefresh: notifier.refresh,
                        child: items.isEmpty
                            ? ListView(
                                children: [
                                  const SizedBox(height: 80),
                                  EmptyView(
                                    icon: Icons.notifications_none_rounded,
                                    title: _unreadOnly ? l10n.notifications_noUnreadNotifications : l10n.notifications_noNotificationsYet,
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(AppTheme.spacing),
                                itemCount: items.length,
                                separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
                                itemBuilder: (context, index) {
                                  final n = items[index];
                                  return _NotificationTile(
                                    notification: n,
                                    onTap: () {
                                      // Consultation notifications open their chat;
                                      // the chat screen clears the rest itself.
                                      if (!n.isRead) notifier.markRead(n.id);
                                      final route = n.routePath;
                                      if (route != null) context.push(route);
                                    },
                                    onDismiss: () => notifier.delete(n.id),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      )),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _NotificationTile({required this.notification, required this.onTap, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(notification.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 20),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
      ),
      onDismissed: (_) => onDismiss(),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppTheme.spacing),
          decoration: BoxDecoration(
            color: notification.isRead ? AppColors.surface : AppColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: notification.isRead ? AppColors.border : AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              if (!notification.isRead)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsetsDirectional.only(end: 10),
                  decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(notification.title,
                        style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(notification.message, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    const SizedBox(height: 6),
                    Text(KhartoumDateFormat('MMM d, h:mm a').format(notification.createdAt),
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
