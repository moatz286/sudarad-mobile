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
import '../../../l10n/generated/app_localizations.dart';

/// Lists the radiologist's teaching-library study bookmarks
/// ([TeachingFavorite]), with their personal notes.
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
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.bookmarks_loadFailed,
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.bookmarks_removeFailed),
          ),
        );
      }
    }
  }

  Future<void> _editNote(TeachingFavorite favorite) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: favorite.notes ?? '');
    final newNotes = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.bookmarks_editNoteDialogTitle),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.bookmarks_noteHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.common_cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.common_save),
          ),
        ],
      ),
    );
    if (newNotes == null || !mounted) return;

    try {
      await _api.updateFavoriteNotes(favorite.id, newNotes);
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              extractApiErrorMessage(
                e,
                fallback: l10n.bookmarks_updateNoteFailed,
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleRelease(TeachingFavorite favorite) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await _api.setFavoriteReleased(
        favorite.id,
        released: !favorite.releasedToLibrary,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              favorite.releasedToLibrary
                  ? l10n.bookmarks_withdrawn
                  : l10n.bookmarks_published,
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: l10n.bookmarks_releaseFailed,
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.bookmarks_title)),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : RefreshIndicator(
              onRefresh: () => withCacheBypass(_load),
              child: (_favorites ?? []).isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 80),
                        EmptyView(
                          icon: Icons.bookmark_border_rounded,
                          title: l10n.bookmarks_emptyTitle,
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppTheme.spacing),
                      itemCount: _favorites!.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AppTheme.gap),
                      itemBuilder: (context, index) {
                        final favorite = _favorites![index];
                        return Container(
                          padding: const EdgeInsets.all(AppTheme.spacing),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                              AppTheme.cardRadius,
                            ),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: TeachingCaseTile(favorite: favorite),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: AppColors.textSecondary,
                                ),
                                tooltip: l10n.bookmarks_editNote,
                                onPressed: () => _editNote(favorite),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  color: AppColors.primary,
                                ),
                                onPressed: () => context.push(
                                  '/radiologist/teaching-library/viewer/${favorite.studyId}',
                                ),
                              ),
                              IconButton(
                                tooltip: favorite.releasedToLibrary
                                    ? l10n.bookmarks_withdraw
                                    : l10n.bookmarks_publish,
                                icon: Icon(
                                  favorite.releasedToLibrary
                                      ? Icons.public_off_outlined
                                      : Icons.public_outlined,
                                  color: favorite.releasedToLibrary
                                      ? AppColors.amber
                                      : AppColors.textSecondary,
                                ),
                                onPressed: () => _toggleRelease(favorite),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppColors.danger,
                                ),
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
