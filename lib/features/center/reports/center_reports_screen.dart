import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/models/report.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/report_filters_sheet.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../second_opinion/request_second_opinion_sheet.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: lists reports across every study belonging to the center.
class CenterReportsScreen extends StatefulWidget {
  const CenterReportsScreen({super.key});

  @override
  State<CenterReportsScreen> createState() => _CenterReportsScreenState();
}

class _CenterReportsScreenState extends State<CenterReportsScreen> {
  final _api = ReportsApi();
  List<Report>? _reports;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  ReportFilters _filters = ReportFilters.empty;

  ReportStatus? _statusFilter;
  String? _radiologistFilter;
  bool _showArchived = false;
  List<CenterRadiologistOption> _radiologistOptions = const [];
  String? _approvingId;
  final Set<String> _archiving = {};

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
      final results = await Future.wait([
        _fetchPage(1),
        if (_radiologistOptions.isEmpty) _api.centerRadiologistOptions(),
      ]);
      if (!mounted) return;
      final first = results[0] as ReportPage;
      setState(() {
        _reports = first.reports;
        _page = first.page;
        _totalPages = first.totalPages;
        if (results.length > 1) _radiologistOptions = results[1] as List<CenterRadiologistOption>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.centerReports_loadError);
        _loading = false;
      });
    }
  }

  Future<ReportPage> _fetchPage(int page) => _api.list(
        '/reports/center',
        status: _statusFilter,
        radiologistId: _radiologistFilter,
        modality: _filters.modality,
        startDate: _filters.startDate,
        endDate: _filters.endDate,
        archived: _showArchived,
        page: page,
      );

  Future<void> _loadMore() async {
    if (_loadingMore || _page >= _totalPages) return;
    setState(() => _loadingMore = true);
    try {
      final next = await _fetchPage(_page + 1);
      if (!mounted) return;
      setState(() {
        _reports = [...?_reports, ...next.reports];
        _page = next.page;
        _totalPages = next.totalPages;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.centerReports_loadError)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _openFilters() async {
    final result = await ReportFiltersSheet.show(context, _filters);
    if (result == null) return;
    _filters = result;
    _load();
  }

  Future<void> _approve(Report r) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _approvingId = r.id);
    try {
      await _api.approve(r.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.centerReports_approveSuccess)));
      }
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.centerReports_approveError)));
      }
    } finally {
      if (mounted) setState(() => _approvingId = null);
    }
  }

  Future<void> _requestSecondOpinion(Report r) async {
    final created = await RequestSecondOpinionSheet.show(context, studyId: r.studyId, originalReportId: r.id);
    if (created != null && mounted) {
      context.push('/center/second-opinions/${created.id}', extra: created);
    }
  }

  Future<void> _toggleArchive(Report r) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _archiving.add(r.id));
    try {
      if (r.archivedAt == null) {
        await _api.archive(r.id);
      } else {
        await _api.unarchive(r.id);
      }
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(r.archivedAt == null ? l10n.centerReports_archiveSuccess : l10n.centerReports_unarchiveSuccess)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.centerReports_archiveFailed)));
      }
    } finally {
      if (mounted) setState(() => _archiving.remove(r.id));
    }
  }

  List<Report> get _filtered {
    var list = _reports ?? [];
    list = list.where((r) => _showArchived ? r.archivedAt != null : r.archivedAt == null).toList();
    if (_statusFilter != null) list = list.where((r) => r.status == _statusFilter).toList();
    if (_radiologistFilter != null) list = list.where((r) => r.radiologistId == _radiologistFilter).toList();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.common_reports)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody()),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip(l10n.common_all, _statusFilter == null, () { _statusFilter = null; _load(); }),
                for (final status in ReportStatus.values)
                  _filterChip(
                    StatusBadge.forStatus(status.toJson(), l10n).label,
                    _statusFilter == status,
                    () { _statusFilter = status; _load(); },
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: FilterChip(
                    label: Text(l10n.centerReports_archivedFilter),
                    selected: _showArchived,
                    onSelected: (v) { _showArchived = v; _load(); },
                    selectedColor: AppColors.primary.withValues(alpha: 0.25),
                    labelStyle: TextStyle(
                      color: _showArchived ? AppColors.primary : AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ActionChip(
                    avatar: Icon(Icons.filter_list,
                        size: 16,
                        color: _filters.isActive ? AppColors.primary : AppColors.textSecondary),
                    label: Text(l10n.reportFilters_title),
                    onPressed: _openFilters,
                    labelStyle: TextStyle(
                      color: _filters.isActive ? AppColors.primary : AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_radiologistOptions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
            child: DropdownButtonFormField<String?>(
              key: ValueKey('radFilter-$_radiologistFilter'),
              initialValue: _radiologistFilter,
              dropdownColor: AppColors.surface,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.centerReports_filterByRadiologist, isDense: true),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.common_all)),
                for (final r in _radiologistOptions) DropdownMenuItem(value: r.id, child: Text(r.name)),
              ],
              onChanged: (v) { _radiologistFilter = v; _load(); },
            ),
          ),
        const SizedBox(height: 4),
        Expanded(child: _buildList()),
        if (_page < _totalPages)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextButton(
              onPressed: _loadingMore ? null : _loadMore,
              child: _loadingMore
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l10n.reportFilters_loadMore),
            ),
          ),
      ],
    );
  }

  Widget _buildList() {
    final l10n = AppLocalizations.of(context)!;
    final list = _filtered;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(icon: Icons.description_outlined, title: l10n.centerReports_emptyTitle),
          ],
        ),
      );
    }
    final dateFormat = KhartoumDateFormat('MMM d, yyyy');
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) {
          final r = list[index];
          final canApprove = r.status == ReportStatus.final_ && r.approvedAt == null;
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
                InkWell(
                  onTap: () => context.push('/center/reports/${r.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(r.patientName ?? l10n.centerReports_studyFallbackLabel(r.studyId.substring(0, 8)),
                                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                          ),
                          StatusBadge.forStatus(r.status.toJson(), l10n),
                          if (r.approvedAt != null) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.verified_rounded, color: AppColors.success, size: 16),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (r.radiologistName != null)
                        Text(l10n.common_doctorNameLabel(r.radiologistName!),
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      const SizedBox(height: 6),
                      Text(r.content,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (r.modality != null) ...[
                            ModalityBadge(modality: r.modality!),
                            const SizedBox(width: 8),
                          ],
                          const Spacer(),
                          Text(dateFormat.format(r.createdAt),
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (r.status == ReportStatus.final_)
                      OutlinedButton.icon(
                        onPressed: () => _requestSecondOpinion(r),
                        icon: const Icon(Icons.forum_outlined, size: 16),
                        label: Text(l10n.centerReports_requestSecondOpinion),
                      ),
                    if (canApprove)
                      OutlinedButton.icon(
                        onPressed: _approvingId == r.id ? null : () => _approve(r),
                        icon: const Icon(Icons.check_circle_outline, size: 16),
                        label: Text(_approvingId == r.id ? l10n.centerReports_approvingButton : l10n.centerReports_approveButton),
                      ),
                    OutlinedButton.icon(
                      onPressed: _archiving.contains(r.id) ? null : () => _toggleArchive(r),
                      icon: Icon(r.archivedAt == null ? Icons.archive_outlined : Icons.unarchive_outlined, size: 16),
                      label: Text(r.archivedAt == null ? l10n.centerReports_archiveButton : l10n.centerReports_unarchiveButton),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primary.withValues(alpha: 0.25),
        labelStyle: TextStyle(color: selected ? AppColors.primary : AppColors.textSecondary, fontSize: 12),
      ),
    );
  }
}
