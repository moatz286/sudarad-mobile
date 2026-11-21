import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/teaching_case_tile.dart';
import '../../../core/widgets/payment_otp_dialog.dart';
import '../../../core/api/payments_api.dart' show PaymentsApi;
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Educational content hub: browse posts, mind maps, and quizzes, and
/// manage the paid subscription (via [PaymentsApi]'s Bravo OTP flow) that
/// gates premium content. Also used by the registrar role, reached via a
/// separate route.
class TeachingLibraryScreen extends StatefulWidget {
  const TeachingLibraryScreen({super.key});

  @override
  State<TeachingLibraryScreen> createState() => _TeachingLibraryScreenState();
}

class _TeachingLibraryScreenState extends State<TeachingLibraryScreen> {
  final _api = TeachingLibraryApi();
  final _paymentsApi = PaymentsApi();

  List<LibraryPost>? _posts;
  bool _postsLoading = true;
  String? _postsError;
  String _postsFilter = '';

  List<LibraryMindMap>? _mindMaps;
  bool _mindMapsLoading = true;
  String? _mindMapsError;
  String? _mindMapCategoryFilter;

  List<LibraryQuestion>? _questions;
  bool _questionsLoading = true;
  String? _questionsError;

  List<TeachingFavorite>? _cases;
  bool _casesLoading = true;
  String? _casesError;

  /// Maps a bookmarked study's id to its favorite id, so the Cases tab can
  /// show bookmark state and remove a bookmark without a second lookup.
  Map<String, String> _favoriteIdByStudy = {};

  LibrarySubscription? _subscription;
  bool _subscribing = false;

  bool get _isPremiumUser => _subscription?.isActiveNow ?? false;

  List<LibraryPost> get _filteredPosts {
    final posts = _posts ?? [];
    if (_postsFilter.isEmpty) return posts;
    final q = _postsFilter.toLowerCase();
    return posts
        .where((p) =>
            (p.category?.toLowerCase().contains(q) ?? false) ||
            p.tags.any((t) => t.toLowerCase().contains(q)))
        .toList();
  }

  List<String> get _mindMapCategories {
    final categories = (_mindMaps ?? [])
        .map((m) => m.category)
        .whereType<String>()
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
    categories.sort();
    return categories;
  }

  List<LibraryMindMap> get _filteredMindMaps {
    final mindMaps = _mindMaps ?? [];
    if (_mindMapCategoryFilter == null) return mindMaps;
    return mindMaps.where((m) => m.category == _mindMapCategoryFilter).toList();
  }

  /// Groups questions by category, with the count of questions the current
  /// user can actually access (excludes premium ones when not subscribed).
  List<_QuestionTopic> get _questionTopics {
    final l10n = AppLocalizations.of(context)!;
    final byCategory = <String, List<LibraryQuestion>>{};
    for (final q in _questions ?? []) {
      final category = q.category.isEmpty ? l10n.teachingLibrary_generalCategory : q.category;
      byCategory.putIfAbsent(category, () => []).add(q);
    }
    final topics = byCategory.entries.map((entry) {
      // A question with no answer options can never be "answered" in
      // QuizSessionScreen (Next only enables once an option is picked), so
      // treat it as inaccessible rather than soft-locking the quiz.
      final accessible = entry.value
          .where((q) => (!q.isPremium || _isPremiumUser) && q.options.isNotEmpty)
          .toList();
      // Being locked (accessible is empty) can mean "every question here is
      // premium-gated" or "every question here is unanswerable" (no
      // options) — those need different copy, so track which applies.
      final lockedByPremium = accessible.isEmpty &&
          entry.value.any((q) => q.isPremium && !_isPremiumUser);
      return _QuestionTopic(
        category: entry.key,
        total: entry.value.length,
        accessible: accessible,
        lockedByPremium: lockedByPremium,
      );
    }).toList();
    topics.sort((a, b) => a.category.compareTo(b.category));
    return topics;
  }

  @override
  void initState() {
    super.initState();
    _loadPosts();
    _loadMindMaps();
    _loadQuestions();
    _loadSubscription();
    _loadCases();
    _loadMyFavorites();
  }

  Future<void> _loadPosts() async {
    setState(() {
      _postsLoading = true;
      _postsError = null;
    });
    try {
      final posts = await _api.posts();
      setState(() {
        _posts = posts;
        _postsLoading = false;
      });
    } catch (e) {
      setState(() {
        _postsError = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.teachingLibrary_loadPostsError);
        _postsLoading = false;
      });
    }
  }

  Future<void> _loadMindMaps() async {
    setState(() {
      _mindMapsLoading = true;
      _mindMapsError = null;
    });
    try {
      final mindMaps = await _api.mindMaps();
      setState(() {
        _mindMaps = mindMaps;
        _mindMapsLoading = false;
      });
    } catch (e) {
      setState(() {
        _mindMapsError = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.teachingLibrary_loadMindMapsError);
        _mindMapsLoading = false;
      });
    }
  }

  Future<void> _loadQuestions() async {
    setState(() {
      _questionsLoading = true;
      _questionsError = null;
    });
    try {
      final questions = await _api.questions();
      setState(() {
        _questions = questions;
        _questionsLoading = false;
      });
    } catch (e) {
      setState(() {
        _questionsError = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.teachingLibrary_loadQuestionsError);
        _questionsLoading = false;
      });
    }
  }

  Future<void> _loadCases() async {
    setState(() {
      _casesLoading = true;
      _casesError = null;
    });
    try {
      final cases = await _api.publicCases();
      setState(() {
        _cases = cases;
        _casesLoading = false;
      });
    } catch (e) {
      setState(() {
        _casesError = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.teachingLibrary_loadCasesError);
        _casesLoading = false;
      });
    }
  }

  Future<void> _loadMyFavorites() async {
    try {
      final favorites = await _api.myFavorites();
      if (mounted) {
        setState(() {
          _favoriteIdByStudy = {for (final f in favorites) f.studyId: f.id};
        });
      }
    } catch (_) {
      // Best-effort — bookmark toggles just won't reflect state until retried.
    }
  }

  Future<void> _toggleBookmark(TeachingFavorite item) async {
    final existingFavoriteId = _favoriteIdByStudy[item.studyId];
    try {
      if (existingFavoriteId != null) {
        await _api.removeFavorite(existingFavoriteId);
        if (mounted) {
          setState(() => _favoriteIdByStudy.remove(item.studyId));
        }
      } else {
        final favorite = await _api.addFavorite(item.studyId);
        if (mounted) {
          setState(() => _favoriteIdByStudy[item.studyId] = favorite.id);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extractApiErrorMessage(e,
                fallback: AppLocalizations.of(context)!.teachingLibrary_bookmarkFailed)),
          ),
        );
      }
    }
  }

  Future<void> _loadSubscription() async {
    try {
      final subscription = await _api.getSubscription();
      if (mounted) setState(() => _subscription = subscription);
    } catch (_) {
      // Subscription status is best-effort — treat as "not subscribed".
    }
  }

  // Opens the Bravo OTP payment dialog for the chosen plan — the
  // subscription only activates once the payment is confirmed, matching
  // sudarad-frontend's LibraryPage.tsx.
  Future<void> _handleSubscribe(String plan) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _subscribing = true);
    try {
      final payment = await PaymentOtpDialog.show(
        context,
        title: plan == 'MONTHLY'
            ? l10n.teachingLibrary_monthlySubscriptionTitle
            : l10n.teachingLibrary_yearlySubscriptionTitle,
        amountLabel: plan == 'MONTHLY'
            ? l10n.teachingLibrary_payMonthlySubscription
            : l10n.teachingLibrary_payYearlySubscription,
        askAccount: false,
        onSaveWallet: _paymentsApi.saveRadiologistWallet,
        onInitiateVerification: _paymentsApi.initiateWalletVerification,
        onInitiate: (_) => _paymentsApi.initiateLibrarySubscriptionPayment(plan),
      );
      if (payment == null || !mounted) return;

      final subscription = await _api.getSubscription();
      if (mounted) setState(() => _subscription = subscription);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.teachingLibrary_subscriptionActivated)),
        );
      }
    } finally {
      if (mounted) setState(() => _subscribing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, AppTheme.gap),
            child: _buildSubscriptionBanner(),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: l10n.teachingLibrary_tabCases),
              Tab(text: l10n.teachingLibrary_tabPosts),
              Tab(text: l10n.teachingLibrary_tabMindMaps),
              Tab(text: l10n.teachingLibrary_tabQuestions),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCasesTab(),
                _buildPostsTab(),
                _buildMindMapsTab(),
                _buildQuestionsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionBanner() {
    final l10n = AppLocalizations.of(context)!;
    final subscription = _subscription;
    if (subscription != null && subscription.isActiveNow) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: 0.12),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.workspace_premium, size: 16, color: AppColors.amber),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.teachingLibrary_premiumActiveUntil(
                    KhartoumDateFormat.yMMMd().format(subscription.expiresAt)),
                style: const TextStyle(color: AppColors.amber, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.spacing),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.primary, AppColors.indigo]),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium, size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Text(l10n.teachingLibrary_unlockPremiumContent,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.teachingLibrary_premiumBannerDescription,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: AppTheme.gap),
          Row(
            children: [
              OutlinedButton(
                onPressed: _subscribing ? null : () => _handleSubscribe('MONTHLY'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  side: BorderSide.none,
                ),
                child: Text(l10n.teachingLibrary_monthly),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: _subscribing ? null : () => _handleSubscribe('YEARLY'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppColors.amber,
                  foregroundColor: Colors.black,
                  side: BorderSide.none,
                ),
                child: Text(l10n.teachingLibrary_yearly),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCasesTab() {
    final l10n = AppLocalizations.of(context)!;
    if (_casesLoading) return const LoadingShimmerList();
    if (_casesError != null) {
      return ErrorView(message: _casesError!, onRetry: _loadCases);
    }
    final cases = _cases ?? [];
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(() async {
        await Future.wait([_loadCases(), _loadMyFavorites()]);
      }),
      child: cases.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyView(icon: Icons.image_search_rounded, title: l10n.teachingLibrary_noCasesYet),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: cases.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) {
                final item = cases[index];
                final bookmarked = _favoriteIdByStudy.containsKey(item.studyId);
                return InkWell(
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  onTap: () => context.push('/radiologist/teaching-library/viewer/${item.studyId}'),
                  child: Container(
                    padding: const EdgeInsets.all(AppTheme.spacing),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: TeachingCaseTile(favorite: item)),
                        IconButton(
                          icon: Icon(
                            bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                            color: bookmarked ? AppColors.primary : AppColors.textMuted,
                          ),
                          onPressed: () => _toggleBookmark(item),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildPostsTab() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 0),
          child: TextField(
            onChanged: (v) => setState(() => _postsFilter = v),
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
            decoration: InputDecoration(
              hintText: l10n.teachingLibrary_filterHint,
              hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
              prefixIcon: const Icon(Icons.filter_list, size: 18, color: AppColors.textMuted),
              isDense: true,
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ),
        Expanded(
          child: _postsLoading
              ? const LoadingShimmerList()
              : _postsError != null
                  ? ErrorView(message: _postsError!, onRetry: _loadPosts)
                  : _buildPostsList(),
        ),
      ],
    );
  }

  Widget _buildPostsList() {
    final l10n = AppLocalizations.of(context)!;
    final posts = _filteredPosts;
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_loadPosts),
      child: posts.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyView(icon: Icons.school_outlined, title: l10n.teachingLibrary_noPostsYet),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: posts.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) {
                final post = posts[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  onTap: () => context.push('/radiologist/teaching-library/post', extra: post),
                  child: Container(
                    padding: const EdgeInsets.all(AppTheme.spacing),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (post.imageUrl != null && post.imageUrl!.isNotEmpty) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
                            child: CachedNetworkImage(
                              imageUrl: post.imageUrl!,
                              width: double.infinity,
                              height: 120,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                height: 120,
                                color: AppColors.surfaceAlt,
                              ),
                              errorWidget: (context, url, error) => Container(
                                height: 120,
                                color: AppColors.surfaceAlt,
                                child: const Icon(Icons.broken_image_outlined,
                                    color: AppColors.textMuted),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppTheme.gap),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (post.isPinned)
                              const Padding(
                                padding: EdgeInsetsDirectional.only(end: 6, top: 2),
                                child: Icon(Icons.push_pin, size: 14, color: AppColors.primary),
                              ),
                            Expanded(
                              child: Text(post.title,
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          post.content,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                        ),
                        if (post.category != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Chip(
                              label: Text(post.category!, style: const TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildMindMapsTab() {
    final l10n = AppLocalizations.of(context)!;
    if (_mindMapsLoading) return const LoadingShimmerList();
    if (_mindMapsError != null) {
      return ErrorView(message: _mindMapsError!, onRetry: _loadMindMaps);
    }
    final categories = _mindMapCategories;
    final mindMaps = _filteredMindMaps;
    return Column(
      children: [
        if (categories.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 0),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: Text(l10n.teachingLibrary_allCategories),
                    selected: _mindMapCategoryFilter == null,
                    onSelected: (_) => setState(() => _mindMapCategoryFilter = null),
                  ),
                  for (final category in categories)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: ChoiceChip(
                        label: Text(category),
                        selected: _mindMapCategoryFilter == category,
                        onSelected: (_) => setState(() => _mindMapCategoryFilter = category),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => withCacheBypass(_loadMindMaps),
            child: mindMaps.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      EmptyView(icon: Icons.hub_outlined, title: l10n.teachingLibrary_noMindMapsYet),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppTheme.spacing),
                    itemCount: mindMaps.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
                    itemBuilder: (context, index) {
                      final mindMap = mindMaps[index];
                      if (mindMap.isPremium && !_isPremiumUser) {
                        return _LockStubCard(title: mindMap.title);
                      }
                      return InkWell(
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        onTap: () =>
                            context.push('/radiologist/teaching-library/mindmap', extra: mindMap),
                        child: Container(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (mindMap.coverUrl != null && mindMap.coverUrl!.isNotEmpty) ...[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
                                  child: CachedNetworkImage(
                                    imageUrl: mindMap.coverUrl!,
                                    width: double.infinity,
                                    height: 120,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => Container(
                                      height: 120,
                                      color: AppColors.surfaceAlt,
                                    ),
                                    errorWidget: (context, url, error) => Container(
                                      height: 120,
                                      color: AppColors.surfaceAlt,
                                      child: const Icon(Icons.broken_image_outlined,
                                          color: AppColors.textMuted),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: AppTheme.gap),
                              ],
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(mindMap.title,
                                        style: const TextStyle(
                                            color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                                  ),
                                  if (mindMap.isPremium)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.primary.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(l10n.teachingLibrary_premiumBadge,
                                          style: const TextStyle(
                                              color: AppColors.primary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                ],
                              ),
                              if (mindMap.description != null && mindMap.description!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  mindMap.description!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                                ),
                              ],
                              if (mindMap.category != null) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Chip(
                                    label: Text(mindMap.category!, style: const TextStyle(fontSize: 11)),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionsTab() {
    final l10n = AppLocalizations.of(context)!;
    if (_questionsLoading) return const LoadingShimmerList();
    if (_questionsError != null) {
      return ErrorView(message: _questionsError!, onRetry: _loadQuestions);
    }
    final topics = _questionTopics;
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_loadQuestions),
      child: topics.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyView(icon: Icons.quiz_outlined, title: l10n.teachingLibrary_noQuestionsYet),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: topics.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) {
                final topic = topics[index];
                final locked = topic.accessible.isEmpty;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  onTap: locked
                      ? null
                      : () => context.push(
                            '/radiologist/teaching-library/quiz',
                            extra: {'category': topic.category, 'questions': topic.accessible},
                          ),
                  child: Opacity(
                    opacity: locked ? 0.6 : 1,
                    child: Container(
                      padding: const EdgeInsets.all(AppTheme.spacing),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(locked ? Icons.lock_outline : Icons.quiz_outlined,
                                color: AppColors.primary, size: 20),
                          ),
                          const SizedBox(width: AppTheme.gap),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(topic.category,
                                    style: const TextStyle(
                                        color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(
                                  locked
                                      ? topic.lockedByPremium
                                          ? l10n.teachingLibrary_premiumLockedSubscribe
                                          : l10n.teachingLibrary_noQuestionsInTopic
                                      : l10n.teachingLibrary_questionCount(topic.accessible.length),
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          if (!locked) const Icon(Icons.chevron_right, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _QuestionTopic {
  final String category;
  final int total;
  final List<LibraryQuestion> accessible;
  final bool lockedByPremium;

  _QuestionTopic({
    required this.category,
    required this.total,
    required this.accessible,
    required this.lockedByPremium,
  });
}

class _LockStubCard extends StatelessWidget {
  final String title;

  const _LockStubCard({required this.title});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Opacity(
      opacity: 0.75,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock_outline, size: 20, color: AppColors.textMuted),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(l10n.teachingLibrary_premiumLockedSubscribe,
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
