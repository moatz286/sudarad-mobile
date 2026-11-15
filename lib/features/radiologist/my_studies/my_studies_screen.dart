import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/reports_api.dart';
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
  final _reportsApi = ReportsApi();
  List<Study>? _studies;
  bool _loading = true;
  String? _error;
  String? _openingStudyId;
  final Set<String> _cancelling = {};
  final Set<String> _extending = {};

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

  // Completed studies have no report id on hand — only the finalized
  // ReportDetailScreen is meaningful for a completed study, so look its
  // report up by study id before navigating. Falls back to the viewer if
  // that lookup fails, so a tap never dead-ends.
  Future<void> _openStudy(Study study) async {
    if (study.status != StudyStatus.completed) {
      // Details first — the viewer is one tap further, from that screen.
      context.push('/radiologist/studies/${study.id}');
      return;
    }
    setState(() => _openingStudyId = study.id);
    try {
      final reports = await _reportsApi.byStudy(study.id);
      if (!mounted) return;
      if (reports.isEmpty) {
        context.push('/radiologist/viewer/${study.id}');
        return;
      }
      reports.sort((a, b) => b.version.compareTo(a.version));
      context.push('/radiologist/reports/${reports.first.id}');
    } catch (e) {
      if (!mounted) return;
      context.push('/radiologist/viewer/${study.id}');
    } finally {
      if (mounted) setState(() => _openingStudyId = null);
    }
  }

  Future<void> _cancelClaim(Study study) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.myStudies_cancelClaimDialogTitle),
        content: Text(l10n.myStudies_cancelClaimDialogMessage),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.myStudies_cancelClaim),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancelling.add(study.id));
    try {
      await _api.cancelClaim(study.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.myStudies_cancelClaimSuccess)),
        );
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extractApiErrorMessage(e, fallback: l10n.myStudies_cancelClaimFailed)),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling.remove(study.id));
    }
  }

  Future<void> _extendDeadline(Study study) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _extending.add(study.id));
    try {
      await _api.extendDeadline(study.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.myStudies_extendDeadlineSuccess)),
        );
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extractApiErrorMessage(e, fallback: l10n.myStudies_extendDeadlineFailed)),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _extending.remove(study.id));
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
        if (_openingStudyId != null) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: _loading
              ? const LoadingShimmerList()
              : _error != null
                  ? ErrorView(message: _error!, onRetry: _load)
                  : RefreshIndicator(
                      onRefresh: () => withCacheBypass(_load),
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
                                final card = StudyCard(
                                  study: study,
                                  onTap: _openingStudyId == null
                                      ? () => _openStudy(study)
                                      : null,
                                );
                                // Only an active (not yet completed) claim can
                                // be cancelled — that's tab 0.
                                if (_tabController.index != 0) return card;
                                final cancelling = _cancelling.contains(study.id);
                                final extending = _extending.contains(study.id);
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    card,
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: extending ? null : () => _extendDeadline(study),
                                            child: extending
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child: CircularProgressIndicator(strokeWidth: 2),
                                                  )
                                                : Text(l10n.myStudies_extendDeadline),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: cancelling ? null : () => _cancelClaim(study),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppColors.danger,
                                              side: const BorderSide(color: AppColors.danger),
                                            ),
                                            child: cancelling
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.danger),
                                                  )
                                                : Text(l10n.myStudies_cancelClaim),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
        ),
      ],
    );
  }
}
