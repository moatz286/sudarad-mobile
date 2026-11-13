import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/report_templates_api.dart';
import '../../../core/widgets/report_filters_sheet.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/models/report.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Two-tab screen: the radiologist's authored reports, and their saved
/// [ReportTemplate]s (create/edit/delete boilerplate for report drafting).
class RadiologistReportsScreen extends StatefulWidget {
  const RadiologistReportsScreen({super.key});

  @override
  State<RadiologistReportsScreen> createState() => _RadiologistReportsScreenState();
}

class _RadiologistReportsScreenState extends State<RadiologistReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.radReports_title),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.radReports_tabMyReports),
            Tab(text: l10n.radReports_tabTemplates),
          ],
        ),
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: TabBarView(
        controller: _tabController,
        children: const [
          _MyReportsTab(),
          _TemplatesTab(),
        ],
      )),
    );
  }
}

class _MyReportsTab extends StatefulWidget {
  const _MyReportsTab();

  @override
  State<_MyReportsTab> createState() => _MyReportsTabState();
}

class _MyReportsTabState extends State<_MyReportsTab> {
  final _api = ReportsApi();
  List<Report>? _reports;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  ReportFilters _filters = ReportFilters.empty;

  ReportStatus? _statusFilter;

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
      final first = await _fetchPage(1);
      if (!mounted) return;
      setState(() {
        _reports = first.reports;
        _page = first.page;
        _totalPages = first.totalPages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.radReports_loadFailed);
        _loading = false;
      });
    }
  }

  Future<ReportPage> _fetchPage(int page) => _api.list(
        '/reports/my',
        status: _statusFilter,
        modality: _filters.modality,
        startDate: _filters.startDate,
        endDate: _filters.endDate,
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
            SnackBar(content: Text(AppLocalizations.of(context)!.radReports_loadFailed)));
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

  List<Report> get _filtered {
    var list = _reports ?? [];
    return list; // status/modality/date filtering is server-side
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip(l10n.radReports_filterAll, _statusFilter == null, () { _statusFilter = null; _load(); }),
                for (final status in ReportStatus.values)
                  _filterChip(
                    StatusBadge.forStatus(status.toJson(), l10n).label,
                    _statusFilter == status,
                    () { _statusFilter = status; _load(); },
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
        Expanded(
          child: _loading
              ? const LoadingShimmerList()
              : _error != null
                  ? ErrorView(message: _error!, onRetry: _load)
                  : _buildList(),
        ),
        if (!_loading && _error == null && _page < _totalPages)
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
            EmptyView(icon: Icons.description_outlined, title: l10n.radReports_emptyReports),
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
          return InkWell(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            onTap: () => context.push('/radiologist/reports/${r.id}'),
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(r.patientName ?? l10n.radReports_studyFallback(r.studyId.substring(0, 8)),
                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                      ),
                      StatusBadge.forStatus(r.status.toJson(), l10n),
                    ],
                  ),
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

class _TemplatesTab extends StatefulWidget {
  const _TemplatesTab();

  @override
  State<_TemplatesTab> createState() => _TemplatesTabState();
}

class _TemplatesTabState extends State<_TemplatesTab> {
  final _api = ReportTemplatesApi();
  List<ReportTemplate>? _templates;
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
      final templates = await _api.list();
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.radReports_loadTemplatesFailed);
        _loading = false;
      });
    }
  }

  Future<void> _openEditor({ReportTemplate? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _TemplateEditorSheet(api: _api, existing: existing),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(ReportTemplate template) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.radReports_deleteTemplateTitle),
        content: Text(l10n.radReports_deleteTemplateConfirm(template.title)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.common_delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _api.delete(template.id);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.radReports_deleteTemplateFailed)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        child: const Icon(Icons.add),
      ),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildList(),
    );
  }

  Widget _buildList() {
    final l10n = AppLocalizations.of(context)!;
    final list = _templates ?? [];
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(
              icon: Icons.article_outlined,
              title: l10n.radReports_emptyTemplatesTitle,
              subtitle: l10n.radReports_emptyTemplatesSubtitle,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
            AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 80),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) {
          final t = list[index];
          return InkWell(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            onTap: () => _openEditor(existing: t),
            child: Container(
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(t.title,
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                            ),
                            if (t.isDefault)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(l10n.radReports_defaultBadge,
                                    style: const TextStyle(color: AppColors.primary, fontSize: 10, fontWeight: FontWeight.w700)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [t.modality, if (t.modalitySubtype != null) t.modalitySubtype].join(' • '),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _delete(t),
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TemplateEditorSheet extends StatefulWidget {
  final ReportTemplatesApi api;
  final ReportTemplate? existing;

  const _TemplateEditorSheet({required this.api, this.existing});

  @override
  State<_TemplateEditorSheet> createState() => _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends State<_TemplateEditorSheet> {
  late final _titleController = TextEditingController(text: widget.existing?.title ?? '');
  late final _contentController = TextEditingController(text: widget.existing?.content ?? '');
  late final _impressionController = TextEditingController(text: widget.existing?.impression ?? '');
  late String _modality = widget.existing?.modality ?? reportTemplateModalities.first;
  late bool _isDefault = widget.existing?.isDefault ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _impressionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = AppLocalizations.of(context)!.radReports_titleRequired);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.existing != null) {
        await widget.api.update(
          widget.existing!.id,
          title: _titleController.text.trim(),
          modality: _modality,
          content: _contentController.text.trim(),
          impression: _impressionController.text.trim(),
          isDefault: _isDefault,
        );
      } else {
        await widget.api.create(
          title: _titleController.text.trim(),
          modality: _modality,
          content: _contentController.text.trim(),
          impression: _impressionController.text.trim(),
          isDefault: _isDefault,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.radReports_saveTemplateFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.only(
        left: AppTheme.spacing,
        right: AppTheme.spacing,
        top: AppTheme.spacing,
        bottom: MediaQuery.of(context).viewInsets.bottom + AppTheme.spacing,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.existing != null ? l10n.radReports_editTemplate : l10n.radReports_newTemplate,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppTheme.spacing),
            TextField(controller: _titleController, decoration: InputDecoration(labelText: l10n.radReports_titleFieldLabel)),
            const SizedBox(height: AppTheme.gap),
            DropdownButtonFormField<String>(
              initialValue: _modality,
              decoration: InputDecoration(labelText: l10n.radReports_modalityFieldLabel),
              items: reportTemplateModalities.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: (v) => setState(() => _modality = v!),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _contentController,
              maxLines: 5,
              decoration: InputDecoration(labelText: l10n.radReports_contentFieldLabel),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _impressionController,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.radReports_impressionFieldLabel),
            ),
            const SizedBox(height: AppTheme.gap),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.radReports_setAsDefault),
              value: _isDefault,
              onChanged: (v) => setState(() => _isDefault = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            const SizedBox(height: AppTheme.spacing),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? l10n.radReports_saving : l10n.radReports_saveTemplate),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
