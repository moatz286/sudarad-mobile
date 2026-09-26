import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart' show SharePlus, ShareParams;
import '../../../core/api/support_api.dart';
import '../../../core/models/kb_article.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/providers/support_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Renders one knowledge-base [KbArticle] as markdown, with share and
/// "was this helpful?" actions.
class ArticleDetailScreen extends ConsumerStatefulWidget {
  final String slug;
  const ArticleDetailScreen({super.key, required this.slug});

  @override
  ConsumerState<ArticleDetailScreen> createState() => _ArticleDetailScreenState();
}

class _ArticleDetailScreenState extends ConsumerState<ArticleDetailScreen> {
  final _api = SupportApi();
  KbArticle? _article;
  bool _loading = true;
  bool _voted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final article = await _api.getKbArticle(widget.slug);
      if (mounted) setState(() { _article = article; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _vote(bool helpful) async {
    if (_voted) return;
    setState(() => _voted = true);
    await ref.read(kbProvider.notifier).markHelpful(widget.slug, helpful);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.articleDetail_thanksForFeedback)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = ref.watch(localeProvider).languageCode == 'ar';
    if (_loading) {
      return const Scaffold(backgroundColor: AppColors.background, body: Center(child: CircularProgressIndicator()));
    }
    final article = _article;
    if (article == null) {
      return Scaffold(backgroundColor: AppColors.background, body: Center(child: Text(l10n.articleDetail_articleNotFound, style: const TextStyle(color: AppColors.textSecondary))));
    }

    final related = ref.read(kbProvider.notifier).getByCategory(article.category).where((a) => a.slug != article.slug).take(3).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(article.displayTitle(isArabic), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () => SharePlus.instance.share(
              ShareParams(text: '${article.displayTitle(isArabic)}\nhttps://sudarad.io/support/help/${article.slug}'),
            ),
          ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          Directionality(
            textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
            child: MarkdownBody(
              data: article.displayContent(isArabic),
              styleSheet: MarkdownStyleSheet(
                p: const TextStyle(color: AppColors.textPrimary, fontSize: 15, height: 1.5),
                h1: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                h2: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                strong: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                listBullet: const TextStyle(color: AppColors.textSecondary),
                code: const TextStyle(backgroundColor: AppColors.surfaceAlt, color: AppColors.cyan),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppTheme.cardRadius), border: Border.all(color: AppColors.border)),
            child: Column(
              children: [
                Text(l10n.articleDetail_wasThisHelpful, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _voted ? null : () => _vote(true),
                      icon: const Text('👍'),
                      label: Text(l10n.common_yes),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      onPressed: _voted ? null : () => _vote(false),
                      icon: const Text('👎'),
                      label: Text(l10n.common_no),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (related.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(l10n.articleDetail_relatedArticles, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            for (final r in related)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () => context.push('/support/help/${r.slug}'),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(AppTheme.buttonRadius)),
                    child: Row(
                      children: [
                        Expanded(child: Text(r.displayTitle(isArabic), style: const TextStyle(color: AppColors.textPrimary))),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      )),
    );
  }
}
