import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/kb_article.dart';
import '../../../core/providers/support_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

const _categories = [
  ('GETTING_STARTED', 'Getting Started'),
  ('UPLOAD_METHODS', 'Upload Methods'),
  ('SCANNER_CONFIG', 'Scanner Config'),
  ('STUDY_REQUESTS', 'Study Requests'),
  ('VIEWER', 'Viewer'),
  ('TROUBLESHOOTING', 'Troubleshooting'),
  ('BILLING', 'Billing'),
];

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
    final kbState = ref.watch(kbProvider);
    final articles = _searchResults ??
        (_category != null ? ref.read(kbProvider.notifier).getByCategory(_category!) : kbState.articles);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Help Center')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppTheme.spacing),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(hintText: 'Search articles…', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
              children: [
                _CategoryChip(label: 'All', selected: _category == null, onTap: () => setState(() { _category = null; _searchResults = null; })),
                const SizedBox(width: 8),
                for (final c in _categories) ...[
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
                    ? const EmptyView(icon: Icons.search_off_rounded, title: 'No articles found', subtitle: 'Try a different search or contact support.')
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppTheme.spacing),
                        itemCount: articles.length,
                        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                        itemBuilder: (context, index) {
                          final a = articles[index];
                          final ratio = a.helpful + a.notHelpful > 0 ? '${a.helpfulPercent}% helpful' : null;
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
                                    child: Text(a.category.replaceAll('_', ' '), style: const TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.w600)),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(a.displayTitle, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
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
      ),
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
