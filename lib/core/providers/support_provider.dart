import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/support_api.dart';
import '../models/kb_article.dart';

/// Global, lightweight unread/open-ticket count for the [SupportFab] badge.
/// Per-screen ticket lists (MyTicketsScreen) fetch their own data locally
/// instead of going through this provider, matching the app's existing split
/// between cross-cutting state (here) and per-screen fetches.
class SupportBadgeState {
  final int openTicketCount;
  final bool loading;

  const SupportBadgeState({this.openTicketCount = 0, this.loading = false});

  SupportBadgeState copyWith({int? openTicketCount, bool? loading}) {
    return SupportBadgeState(
      openTicketCount: openTicketCount ?? this.openTicketCount,
      loading: loading ?? this.loading,
    );
  }
}

/// Polls the open-ticket count every 60 seconds for the app's lifetime.
class SupportBadgeNotifier extends StateNotifier<SupportBadgeState> {
  SupportBadgeNotifier() : super(const SupportBadgeState()) {
    _startPolling();
  }

  final _api = SupportApi();
  Timer? _timer;

  void _startPolling() {
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  /// Refetches the open-ticket count. Silently keeps the last known value
  /// on failure — a stale badge is preferable to erroring the whole app
  /// shell over a background poll.
  Future<void> refresh() async {
    try {
      final result = await _api.getMyTickets(status: 'OPEN', limit: 1);
      state = state.copyWith(openTicketCount: result.total);
    } catch (_) {
      // Silent — badge just keeps its last known value.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Drives the badge count on [SupportFab].
final supportBadgeProvider = StateNotifierProvider<SupportBadgeNotifier, SupportBadgeState>((ref) {
  return SupportBadgeNotifier();
});

/// State for [KbNotifier]: the cached knowledge-base article list.
class KbState {
  final List<KbArticle> articles;
  final bool loading;
  final String? error;

  const KbState({this.articles = const [], this.loading = false, this.error});

  KbState copyWith({List<KbArticle>? articles, bool? loading, String? error}) {
    return KbState(
      articles: articles ?? this.articles,
      loading: loading ?? this.loading,
      error: error,
    );
  }
}

/// Loads and caches the full knowledge-base article list once at creation,
/// then serves category filtering/searching off that cache (except
/// [search], which always hits the backend for fresh results).
class KbNotifier extends StateNotifier<KbState> {
  KbNotifier() : super(const KbState()) {
    refresh();
  }

  final _api = SupportApi();

  /// Reloads the full article list from the backend.
  Future<void> refresh() async {
    state = state.copyWith(loading: true, error: null);
    try {
      final articles = await _api.getKbArticles();
      state = state.copyWith(articles: articles, loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, error: 'Failed to load help articles');
    }
  }

  /// Searches articles server-side; an empty query returns the cached full
  /// list instead of hitting the backend.
  Future<List<KbArticle>> search(String query) async {
    if (query.trim().isEmpty) return state.articles;
    return _api.getKbArticles(search: query.trim());
  }

  /// Filters the cached article list by category, client-side.
  List<KbArticle> getByCategory(String category) =>
      state.articles.where((a) => a.category == category).toList();

  /// Records "was this helpful?" feedback on an article.
  Future<void> markHelpful(String slug, bool helpful) => _api.markArticleHelpful(slug, helpful);
}

/// Cached knowledge-base article state, shared across the help-center screens.
final kbProvider = StateNotifierProvider<KbNotifier, KbState>((ref) {
  return KbNotifier();
});
