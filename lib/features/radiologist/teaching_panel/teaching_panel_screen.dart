import 'package:flutter/material.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../l10n/generated/app_localizations.dart';

const _maxRegistrars = 5;

/// Supervising-specialist screen: manage a roster of up to [_maxRegistrars]
/// registrars, assign/unassign cases to them, and review/approve their
/// draft reports, across three tabs.
class TeachingPanelScreen extends StatefulWidget {
  const TeachingPanelScreen({super.key});

  @override
  State<TeachingPanelScreen> createState() => _TeachingPanelScreenState();
}

class _TeachingPanelScreenState extends State<TeachingPanelScreen> {
  final _api = RegistrarApi();

  List<SpecialistRegistrarLink> _registrars = [];
  List<SpecialistCase> _cases = [];
  List<PendingApproval> _approvals = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      _api.getMyRegistrars().catchError((_) => <SpecialistRegistrarLink>[]),
      _api.getSpecialistCases().catchError((_) => <SpecialistCase>[]),
      _api.getPendingApprovals().catchError((_) => <PendingApproval>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _registrars = results[0] as List<SpecialistRegistrarLink>;
      _cases = results[1] as List<SpecialistCase>;
      _approvals = results[2] as List<PendingApproval>;
      _loading = false;
    });
  }

  int get _activeCount => _registrars.where((r) => r.isActive).length;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(l10n.teachingPanel_title),
          bottom: TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: l10n.teachingPanel_tabRegistrars(_registrars.length)),
              Tab(text: l10n.teachingPanel_tabCases(_cases.length)),
              Tab(text: l10n.teachingPanel_tabApprovals(_approvals.length)),
            ],
          ),
        ),
        // SafeArea: standalone pushed route (not inside RoleShell, which
        // already wraps its own body), so this screen's scrollable content
        // needs its own bottom inset to avoid a 3-button system nav bar on
        // edge-to-edge devices.
        body: SafeArea(child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : TabBarView(
                children: [
                  _RegistrarsTab(
                    api: _api,
                    registrars: _registrars,
                    activeCount: _activeCount,
                    onChanged: _load,
                  ),
                  _CasesTab(api: _api, registrars: _registrars, cases: _cases, onChanged: _load),
                  _ApprovalsTab(api: _api, approvals: _approvals, onChanged: _load),
                ],
              )),
      ),
    );
  }
}

class _RegistrarsTab extends StatefulWidget {
  final RegistrarApi api;
  final List<SpecialistRegistrarLink> registrars;
  final int activeCount;
  final VoidCallback onChanged;

  const _RegistrarsTab({
    required this.api,
    required this.registrars,
    required this.activeCount,
    required this.onChanged,
  });

  @override
  State<_RegistrarsTab> createState() => _RegistrarsTabState();
}

class _RegistrarsTabState extends State<_RegistrarsTab> {
  final _searchController = TextEditingController();
  final _revenueController = TextEditingController();
  List<RegistrarSearchResult>? _results;
  bool _searching = false;
  String? _error;

  Future<void> _search() async {
    final q = _searchController.text.trim();
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await widget.api.searchRegistrars(q);
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (_) {
      setState(() {
        _error = AppLocalizations.of(context)!.teachingPanel_searchFailed;
        _searching = false;
      });
    }
  }

  Future<void> _add(RegistrarSearchResult r) async {
    final revenue = double.tryParse(_revenueController.text.trim());
    try {
      await widget.api.addRegistrar(registrarUserId: r.userId, revenueSharePercent: revenue);
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        final message =
            e is Exception ? _extractMessage(e) : AppLocalizations.of(context)!.teachingPanel_addRegistrarFailed;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  String _extractMessage(Object e) {
    final l10n = AppLocalizations.of(context)!;
    final text = e.toString();
    return text.contains('at most')
        ? l10n.teachingPanel_maxRegistrarsReached(_maxRegistrars)
        : l10n.teachingPanel_addRegistrarFailed;
  }

  Future<void> _updateRevenue(SpecialistRegistrarLink link) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: link.revenueSharePercent?.toString() ?? '');
    final value = await showDialog<double?>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.teachingPanel_revenueShareForName(link.registrarName)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l10n.teachingPanel_revenuePercentLabel),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(double.tryParse(controller.text.trim())),
            child: Text(l10n.common_save),
          ),
        ],
      ),
    );
    if (value == null) return;
    try {
      await widget.api.updateRevenue(registrarUserId: link.registrarUserId, revenueSharePercent: value);
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.teachingPanel_updateRevenueFailed)));
      }
    }
  }

  Future<void> _remove(SpecialistRegistrarLink link) async {
    try {
      await widget.api.removeRegistrar(link.registrarUserId);
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.teachingPanel_removeRegistrarFailed)));
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _revenueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final atCap = widget.activeCount >= _maxRegistrars;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Container(
          padding: const EdgeInsets.all(AppTheme.spacing),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.teachingPanel_addRegistrarHeader(widget.activeCount, _maxRegistrars),
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _searchController,
                enabled: !atCap,
                decoration: InputDecoration(
                  hintText: atCap
                      ? l10n.teachingPanel_removeToAddHint
                      : l10n.teachingPanel_searchByNameOrEmail,
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: atCap ? null : _search,
                  ),
                ),
                onSubmitted: atCap ? null : (_) => _search(),
              ),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _revenueController,
                enabled: !atCap,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.teachingPanel_revenuePercentOptionalLabel),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
              if (_searching) ...[
                const SizedBox(height: AppTheme.gap),
                const Center(child: CircularProgressIndicator(color: AppColors.primary)),
              ] else if (_results != null) ...[
                const SizedBox(height: AppTheme.gap),
                for (final r in _results!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(r.name, style: const TextStyle(color: AppColors.textPrimary)),
                    subtitle: Text(r.email, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    trailing: TextButton(
                      onPressed: atCap ? null : () => _add(r),
                      child: Text(l10n.teachingPanel_add),
                    ),
                  ),
                if (_results!.isEmpty)
                  Text(l10n.teachingPanel_noRegistrarsFound,
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        if (widget.registrars.isEmpty)
          EmptyView(icon: Icons.people_outline, title: l10n.teachingPanel_noRegistrarsYet)
        else
          for (final link in widget.registrars)
            Container(
              margin: const EdgeInsets.only(bottom: AppTheme.gap),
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
                        Text(link.registrarName,
                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                        if (link.institution != null)
                          Text(link.institution!,
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        Text(
                          link.revenueSharePercent != null
                              ? l10n.teachingPanel_revenueStatusLine(
                                  link.revenueSharePercent!,
                                  link.isActive
                                      ? l10n.teachingPanel_statusActive
                                      : l10n.teachingPanel_statusInactive)
                              : l10n.teachingPanel_noRevenueStatusLine(link.isActive
                                  ? l10n.teachingPanel_statusActive
                                  : l10n.teachingPanel_statusInactive),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.textMuted),
                    onPressed: () => _updateRevenue(link),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
                    onPressed: () => _remove(link),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _CasesTab extends StatefulWidget {
  final RegistrarApi api;
  final List<SpecialistRegistrarLink> registrars;
  final List<SpecialistCase> cases;
  final VoidCallback onChanged;

  const _CasesTab({
    required this.api,
    required this.registrars,
    required this.cases,
    required this.onChanged,
  });

  @override
  State<_CasesTab> createState() => _CasesTabState();
}

class _CasesTabState extends State<_CasesTab> {
  final _studyIdController = TextEditingController();
  String? _selectedRegistrarUserId;
  bool _assigning = false;

  Future<void> _assign() async {
    final studyId = _studyIdController.text.trim();
    final registrarUserId = _selectedRegistrarUserId;
    if (studyId.isEmpty || registrarUserId == null) return;
    setState(() => _assigning = true);
    try {
      await widget.api.assignCase(studyId: studyId, registrarUserId: registrarUserId);
      _studyIdController.clear();
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.teachingPanel_assignCaseFailed)));
      }
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _unassign(SpecialistCase c) async {
    try {
      await widget.api.unassignCase(c.id);
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppLocalizations.of(context)!.teachingPanel_unassignCaseFailed)));
      }
    }
  }

  @override
  void dispose() {
    _studyIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final activeRegistrars = widget.registrars.where((r) => r.isActive).toList();
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Container(
          padding: const EdgeInsets.all(AppTheme.spacing),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.teachingPanel_assignCaseHeader,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _studyIdController,
                decoration: InputDecoration(labelText: l10n.teachingPanel_studyIdLabel),
              ),
              const SizedBox(height: AppTheme.gap),
              DropdownButtonFormField<String>(
                initialValue: _selectedRegistrarUserId,
                decoration: InputDecoration(labelText: l10n.teachingPanel_registrarLabel),
                items: [
                  for (final r in activeRegistrars)
                    DropdownMenuItem(value: r.registrarUserId, child: Text(r.registrarName)),
                ],
                onChanged: (v) => setState(() => _selectedRegistrarUserId = v),
              ),
              const SizedBox(height: AppTheme.spacing),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _assigning ? null : _assign,
                  child: Text(_assigning ? l10n.teachingPanel_assigning : l10n.teachingPanel_assign),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        if (widget.cases.isEmpty)
          EmptyView(icon: Icons.assignment_outlined, title: l10n.teachingPanel_noCasesYet)
        else
          for (final c in widget.cases)
            Container(
              margin: const EdgeInsets.only(bottom: AppTheme.gap),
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
                        Text(c.modality ?? c.studyId,
                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                        if (c.registrarName != null)
                          Text(l10n.teachingPanel_assignedTo(c.registrarName!),
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        Text(
                            c.status ??
                                (c.isCompleted
                                    ? l10n.teachingPanel_statusCompleted
                                    : l10n.teachingPanel_statusPending),
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: AppColors.danger),
                    tooltip: l10n.teachingPanel_unassignTooltip,
                    onPressed: () => _unassign(c),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _ApprovalsTab extends StatelessWidget {
  final RegistrarApi api;
  final List<PendingApproval> approvals;
  final VoidCallback onChanged;

  const _ApprovalsTab({required this.api, required this.approvals, required this.onChanged});

  Future<void> _decide(BuildContext context, PendingApproval approval, bool approve) async {
    final l10n = AppLocalizations.of(context)!;
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? l10n.teachingPanel_approveReportTitle : l10n.teachingPanel_rejectReportTitle),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: approve
                ? l10n.teachingPanel_optionalFeedbackLabel
                : l10n.teachingPanel_rejectionReasonLabel,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(approve ? l10n.teachingPanel_approve : l10n.teachingPanel_reject),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await api.approveReport(approval.reportId, approve: approve, note: noteController.text.trim());
      if (approve) {
        try {
          await StudiesApi().complete(approval.studyId);
        } catch (_) {
          // Best-effort: the specialist may not hold the active claim (e.g. it
          // was reassigned), or the study may already be complete. Approval
          // itself already succeeded above, so don't surface this as a failure.
        }
      }
      onChanged();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.teachingPanel_decisionFailed)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (approvals.isEmpty) {
      return EmptyView(icon: Icons.task_alt_outlined, title: l10n.teachingPanel_noPendingApprovals);
    }
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        for (final approval in approvals)
          Container(
            margin: const EdgeInsets.only(bottom: AppTheme.gap),
            padding: const EdgeInsets.all(AppTheme.spacing),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    l10n.teachingPanel_submittedByLine(
                        approval.studyModality ?? l10n.teachingPanel_studyFallback,
                        approval.submitterName),
                    style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(approval.content,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: AppTheme.gap),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _decide(context, approval, false),
                        child: Text(l10n.teachingPanel_reject),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _decide(context, approval, true),
                        child: Text(l10n.teachingPanel_approve),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
