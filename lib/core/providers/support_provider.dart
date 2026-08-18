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

final supportBadgeProvider = StateNotifierProvider<SupportBadgeNotifier, SupportBadgeState>((ref) {
  return SupportBadgeNotifier();
});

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

class KbNotifier extends StateNotifier<KbState> {
  KbNotifier() : super(const KbState()) {
    refresh();
  }

  final _api = SupportApi();

  Future<void> refresh() async {
    state = state.copyWith(loading: true, error: null);
    try {
      final articles = await _api.getKbArticles();
      state = state.copyWith(articles: articles, loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, error: 'Failed to load help articles');
    }
  }

  Future<List<KbArticle>> search(String query) async {
    if (query.trim().isEmpty) return state.articles;
    return _api.getKbArticles(search: query.trim());
  }

  List<KbArticle> getByCategory(String category) =>
      state.articles.where((a) => a.category == category).toList();

  Future<void> markHelpful(String slug, bool helpful) => _api.markArticleHelpful(slug, helpful);
}

final kbProvider = StateNotifierProvider<KbNotifier, KbState>((ref) {
  return KbNotifier();
});
