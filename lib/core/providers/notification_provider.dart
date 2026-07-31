import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/notifications_api.dart';
import '../models/notification.dart';
import '../utils/error_message.dart';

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

class NotificationNotifier extends StateNotifier<NotificationState> {
  NotificationNotifier() : super(const NotificationState()) {
    _startPolling();
  }

  final _api = NotificationsApi();
  Timer? _timer;

  void _startPolling() {
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _pollUnread());
  }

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

  Future<void> _pollUnread() async {
    try {
      final count = await _api.unreadCount();
      state = state.copyWith(unreadCount: count);
    } catch (_) {
      // Silent — badge just keeps its last known value.
    }
  }

  Future<void> markRead(String id) async {
    await _api.markRead(id);
    await refresh();
  }

  Future<void> markAllRead() async {
    await _api.markAllRead();
    await refresh();
  }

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

final notificationProvider =
    StateNotifierProvider<NotificationNotifier, NotificationState>((ref) {
  return NotificationNotifier();
});
