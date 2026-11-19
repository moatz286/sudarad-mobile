import 'dart:async';
import 'package:flutter_riverpod/legacy.dart';
import '../api/notifications_api.dart';
import '../models/notification.dart';
import '../utils/error_message.dart';

/// State for [NotificationNotifier]: the in-app notification feed and
/// unread badge count.
class NotificationState {
  final List<AppNotification> items;
  final int unreadCount;
  final bool loading;
  final String? error;

  const NotificationState({
    this.items = const [],
    this.unreadCount = 0,
    this.loading = false,
    this.error,
  });

  NotificationState copyWith({
    List<AppNotification>? items,
    int? unreadCount,
    bool? loading,
    String? error,
  }) {
    return NotificationState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      loading: loading ?? this.loading,
      error: error,
    );
  }
}

/// Polls the notification feed and unread count on a 30-second timer for
/// the lifetime of the app (this provider is never disposed until the app
/// closes, since it isn't scoped to a screen).
class NotificationNotifier extends StateNotifier<NotificationState> {
  NotificationNotifier() : super(const NotificationState()) {
    _startPolling();
  }

  final _api = NotificationsApi();
  Timer? _timer;

  /// Loads the full feed immediately, then polls just the unread count
  /// (cheaper than a full refresh) every 30 seconds thereafter.
  void _startPolling() {
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _pollUnread());
  }

  /// Reloads the full notification list and recomputes the unread count.
  Future<void> refresh() async {
    state = state.copyWith(loading: true, error: null);
    try {
      final items = await _api.list();
      final unread = items.where((n) => !n.isRead).length;
      state = state.copyWith(items: items, unreadCount: unread, loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, error: friendlyErrorMessage(e, fallback: 'Failed to load notifications'));
    }
  }

  /// Lightweight periodic badge refresh — just the count, not the full list.
  Future<void> _pollUnread() async {
    try {
      final count = await _api.unreadCount();
      state = state.copyWith(unreadCount: count);
    } catch (_) {
      // Silent — badge just keeps its last known value.
    }
  }

  /// Marks one notification read and refreshes the list/badge.
  Future<void> markRead(String id) async {
    await _api.markRead(id);
    await refresh();
  }

  /// Marks every notification read and refreshes.
  Future<void> markAllRead() async {
    await _api.markAllRead();
    await refresh();
  }

  /// Marks read every unread notification about [consultationId]. Called when
  /// the consultation chat opens, so the badge clears however the user got
  /// there (notification list, push tap, inbox, deep link). Best-effort.
  Future<void> markConsultationRead(String consultationId) async {
    try {
      final unread = await _api.list(unreadOnly: true);
      final targets = unread.where((n) => !n.isRead && n.consultationId == consultationId).toList();
      if (targets.isEmpty) return;
      await Future.wait(targets.map((n) => _api.markRead(n.id)));
      await refresh();
    } catch (_) {
      // A stale badge must never get in the way of opening the chat.
    }
  }

  /// Deletes a notification and refreshes.
  Future<void> delete(String id) async {
    await _api.delete(id);
    await refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// App-wide notification feed/badge state.
final notificationProvider =
    StateNotifierProvider<NotificationNotifier, NotificationState>((ref) {
  return NotificationNotifier();
});
