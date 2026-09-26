import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/kb_article.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/providers/support_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Fixed, localized list of knowledge-base categories shown as filter chips.
List<(String, String)> _categoriesFor(AppLocalizations l10n) => [
      ('GETTING_STARTED', l10n.helpCenter_categoryGettingStarted),
      ('UPLOAD_METHODS', l10n.helpCenter_categoryUploadMethods),
      ('SCANNER_CONFIG', l10n.helpCenter_categoryScannerConfig),
      ('STUDY_REQUESTS', l10n.helpCenter_categoryStudyRequests),
      ('VIEWER', l10n.helpCenter_categoryViewer),
      ('TROUBLESHOOTING', l10n.helpCenter_categoryTroubleshooting),
      ('BILLING', l10n.helpCenter_categoryBilling),
    ];

/// Searchable, category-filterable knowledge-base article list, backed by
/// [kbProvider].
class HelpCenterScreen extends ConsumerStatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  ConsumerState<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends ConsumerState<HelpCenterScreen> {
  final _searchController = TextEditingController();
  String? _category;
  List<KbArticle>? _searchResults;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onSearchChanged(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _searchResults = null);
      return;
    }
    final results = await ref.read(kbProvider.notifier).search(query);
    if (mounted) setState(() => _searchResults = results);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = ref.watch(localeProvider).languageCode == 'ar';
    final kbState = ref.watch(kbProvider);
    final articles = _searchResults ??
        (_category != null ? ref.read(kbProvider.notifier).getByCategory(_category!) : kbState.articles);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.helpCenter_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTheme.spacing),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(hintText: l10n.helpCenter_searchHint, prefixIcon: const Icon(Icons.search_rounded)),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
              children: [
                _CategoryChip(label: l10n.common_all, selected: _category == null, onTap: () => setState(() { _category = null; _searchResults = null; })),
                const SizedBox(width: 8),
                for (final c in _categoriesFor(l10n)) ...[
                  _CategoryChip(label: c.$2, selected: _category == c.$1, onTap: () => setState(() { _category = c.$1; _searchResults = null; _searchController.clear(); })),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: kbState.loading
                ? const LoadingShimmerList()
                : articles.isEmpty
                    ? EmptyView(icon: Icons.search_off_rounded, title: l10n.helpCenter_noArticlesFound, subtitle: l10n.helpCenter_noArticlesFoundSubtitle)
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppTheme.spacing),
                        itemCount: articles.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                        itemBuilder: (context, index) {
                          final a = articles[index];
                          final ratio = a.helpful + a.notHelpful > 0 ? l10n.helpCenter_helpfulPercent(a.helpfulPercent) : null;
                          return GestureDetector(
                            onTap: () => context.push('/support/help/${a.slug}'),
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
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(999)),
                                    child: Text(
                                        _categoriesFor(l10n).firstWhere((c) => c.$1 == a.category, orElse: () => (a.category, a.category.replaceAll('_', ' '))).$2,
                                        style: const TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.w600)),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(a.displayTitle(isArabic), style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.visibility_outlined, size: 13, color: AppColors.textMuted),
                                      const SizedBox(width: 4),
                                      Text('${a.viewCount}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                      if (ratio != null) ...[
                                        const SizedBox(width: 12),
                                        Text(ratio, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      )),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());
  }
}
