import 'package:flutter/material.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';

const _maxRegistrars = 5;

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
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Teaching Panel'),
          bottom: TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: 'Registrars (${_registrars.length})'),
              Tab(text: 'Cases (${_cases.length})'),
              Tab(text: 'Approvals (${_approvals.length})'),
            ],
          ),
        ),
        body: _loading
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
              ),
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
        _error = 'Search failed. Please try again.';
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
        final message = e is Exception ? _extractMessage(e) : 'Failed to add registrar';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  String _extractMessage(Object e) {
    final text = e.toString();
    return text.contains('at most')
        ? 'Specialists can teach at most $_maxRegistrars registrars'
        : 'Failed to add registrar';
  }

  Future<void> _updateRevenue(SpecialistRegistrarLink link) async {
    final controller = TextEditingController(text: link.revenueSharePercent?.toString() ?? '');
    final value = await showDialog<double?>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Revenue share for ${link.registrarName}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Revenue %'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(double.tryParse(controller.text.trim())),
            child: const Text('Save'),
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
            .showSnackBar(const SnackBar(content: Text('Failed to update revenue share.')));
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
            .showSnackBar(const SnackBar(content: Text('Failed to remove registrar.')));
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
              Text('Add Registrar (${widget.activeCount}/$_maxRegistrars active)',
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _searchController,
                enabled: !atCap,
                decoration: InputDecoration(
                  hintText: atCap ? 'Remove a registrar to add a new one' : 'Search by name or email',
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
                decoration: const InputDecoration(labelText: 'Revenue % (optional)'),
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
                      child: const Text('Add'),
                    ),
                  ),
                if (_results!.isEmpty)
                  const Text('No registrars found.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        if (widget.registrars.isEmpty)
          const EmptyView(icon: Icons.people_outline, title: 'No registrars yet')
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
                              ? '${link.revenueSharePercent}% revenue · ${link.isActive ? 'Active' : 'Inactive'}'
                              : 'No revenue set · ${link.isActive ? 'Active' : 'Inactive'}',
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
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Failed to assign case. Check the Study ID.')));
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to unassign case.')));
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
              const Text('Assign Case', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _studyIdController,
                decoration: const InputDecoration(labelText: 'Study ID'),
              ),
              const SizedBox(height: AppTheme.gap),
              DropdownButtonFormField<String>(
                initialValue: _selectedRegistrarUserId,
                decoration: const InputDecoration(labelText: 'Registrar'),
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
                  child: Text(_assigning ? 'Assigning...' : 'Assign'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        if (widget.cases.isEmpty)
          const EmptyView(icon: Icons.assignment_outlined, title: 'No cases assigned yet')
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
                          Text('Assigned to ${c.registrarName}',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        Text(c.status ?? (c.isCompleted ? 'Completed' : 'Pending'),
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20, color: AppColors.danger),
                    tooltip: 'Unassign',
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
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? 'Approve report' : 'Reject report'),
        content: TextField(
          controller: noteController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: approve ? 'Optional feedback' : 'Reason for rejection (optional)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(approve ? 'Approve' : 'Reject'),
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to submit decision.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (approvals.isEmpty) {
      return const EmptyView(icon: Icons.task_alt_outlined, title: 'No reports pending approval');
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
                Text('${approval.studyModality ?? 'Study'} · Submitted by ${approval.submitterName}',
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
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _decide(context, approval, true),
                        child: const Text('Approve'),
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
