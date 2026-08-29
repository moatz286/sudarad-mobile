import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Lists studies currently assigned to the radiologist, split into
/// in-progress vs. completed tabs.
class MyStudiesScreen extends StatefulWidget {
  const MyStudiesScreen({super.key});

  @override
  State<MyStudiesScreen> createState() => _MyStudiesScreenState();
}

class _MyStudiesScreenState extends State<MyStudiesScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _api = StudiesApi();
  List<Study>? _studies;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final claimed = await _api.myStudies(status: StudyStatus.claimed);
      final inProgress = await _api.myStudies(status: StudyStatus.inProgress);
      final completed = await _api.myStudies(status: StudyStatus.completed);
      setState(() {
        _studies = [...claimed, ...inProgress, ...completed];
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.myStudies_loadFailed);
        _loading = false;
      });
    }
  }

  List<Study> get _current {
    final list = _studies ?? [];
    if (_tabController.index == 0) {
      return list.where((s) => s.status == StudyStatus.claimed || s.status == StudyStatus.inProgress).toList();
    }
    return list.where((s) => s.status == StudyStatus.completed).toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Material(
          color: AppColors.background,
          child: TabBar(
            controller: _tabController,
            tabs: [Tab(text: l10n.myStudies_tabInProgress), Tab(text: l10n.myStudies_tabCompleted)],
          ),
        ),
        Expanded(
          child: _loading
              ? const LoadingShimmerList()
              : _error != null
                  ? ErrorView(message: _error!, onRetry: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _current.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 80),
                                EmptyView(icon: Icons.assignment_late_outlined, title: l10n.myStudies_emptyTitle),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(AppTheme.spacing),
                              itemCount: _current.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                              itemBuilder: (context, index) {
                                final study = _current[index];
                                return StudyCard(
                                  study: study,
                                  onTap: () => context.push(
                                    study.status == StudyStatus.completed
                                        ? '/radiologist/viewer/${study.id}'
                                        : '/radiologist/viewer/${study.id}',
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
