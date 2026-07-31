import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';

class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key});

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  final _api = TeachingLibraryApi();
  List<TeachingFavorite>? _favorites;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final favorites = await _api.myFavorites();
      setState(() {
        _favorites = favorites;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: 'Failed to load bookmarks');
        _loading = false;
      });
    }
  }

  Future<void> _remove(String id) async {
    try {
      await _api.removeFavorite(id);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to remove bookmark')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Bookmarks')),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: (_favorites ?? []).isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 80),
                            EmptyView(icon: Icons.bookmark_border_rounded, title: 'No bookmarked cases yet'),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          itemCount: _favorites!.length,
                          separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                          itemBuilder: (context, index) {
                            final favorite = _favorites![index];
                            return Container(
                              padding: const EdgeInsets.all(AppTheme.spacing),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (favorite.patientName != null) ...[
                                          Row(
                                            children: [
                                              if (favorite.modality != null) ...[
                                                ModalityBadge(modality: favorite.modality!),
                                                const SizedBox(width: 8),
                                              ],
                                              Expanded(
                                                child: Text(favorite.patientName!,
                                                    style: const TextStyle(
                                                        color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                              ),
                                            ],
                                          ),
                                          if (favorite.centerName != null) ...[
                                            const SizedBox(height: 4),
                                            Text(favorite.centerName!,
                                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                          ],
                                          if (favorite.createdAt != null) ...[
                                            const SizedBox(height: 2),
                                            Text('Saved ${DateFormat.yMMMd().format(favorite.createdAt!)}',
                                                style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                          ],
                                        ] else
                                          Text('Study ${favorite.studyId.substring(0, 8)}...',
                                              style: const TextStyle(
                                                  color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                        if (favorite.notes != null && favorite.notes!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(favorite.notes!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.visibility_outlined, color: AppColors.primary),
                                    onPressed: () => context.push('/radiologist/viewer/${favorite.studyId}'),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                                    onPressed: () => _remove(favorite.id),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
