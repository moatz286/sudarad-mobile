import 'package:flutter/material.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class TeachingLibraryScreen extends StatefulWidget {
  const TeachingLibraryScreen({super.key});

  @override
  State<TeachingLibraryScreen> createState() => _TeachingLibraryScreenState();
}

class _TeachingLibraryScreenState extends State<TeachingLibraryScreen> {
  final _api = TeachingLibraryApi();
  List<LibraryPost>? _posts;
  bool _loading = true;
  String? _error;
  Modality? _modalityFilter;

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
      final posts = _modalityFilter != null
          ? await _api.byModality(_modalityFilter!.toJson())
          : await _api.posts();
      setState(() {
        _posts = posts;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Failed to load teaching library';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _modalityFilter == null,
                  onSelected: (_) {
                    setState(() => _modalityFilter = null);
                    _load();
                  },
                ),
                for (final m in Modality.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(m.label),
                      selected: _modalityFilter == m,
                      onSelected: (_) {
                        setState(() => _modalityFilter = m);
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const LoadingShimmerList()
              : _error != null
                  ? ErrorView(message: _error!, onRetry: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: (_posts ?? []).isEmpty
                          ? ListView(
                              children: const [
                                SizedBox(height: 80),
                                EmptyView(icon: Icons.school_outlined, title: 'No teaching cases yet'),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(AppTheme.spacing, 0, AppTheme.spacing, AppTheme.spacing),
                              itemCount: _posts!.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                              itemBuilder: (context, index) {
                                final post = _posts![index];
                                return Container(
                                  padding: const EdgeInsets.all(AppTheme.spacing),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(post.title,
                                          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 6),
                                      Text(
                                        post.content,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
        ),
      ],
    );
  }
}
