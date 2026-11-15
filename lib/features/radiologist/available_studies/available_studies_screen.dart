import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Lists unclaimed studies available to this radiologist. The backend's
/// only radiologist-facing study list endpoint is
/// `/studies/radiologist/my-studies?status=`; for `status=PENDING` this
/// returns the eligible/claimable pool (server-side already applies
/// center-exclusivity/tier rules), while other statuses return studies this
/// radiologist has actually claimed (see MyStudiesScreen).
class AvailableStudiesScreen extends StatefulWidget {
  const AvailableStudiesScreen({super.key});

  @override
  State<AvailableStudiesScreen> createState() => _AvailableStudiesScreenState();
}

class _AvailableStudiesScreenState extends State<AvailableStudiesScreen> {
  final _api = StudiesApi();
  final _radiologistApi = RadiologistApi();
  List<Study>? _studies;
  bool _loading = true;
  String? _error;
  Modality? _modalityFilter;
  bool _urgentOnly = false;
  String _searchQuery = '';
  final Set<String> _claiming = {};
  int? _availableSlots;

  @override
  void initState() {
    super.initState();
    _load();
    _loadSlots();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final studies = await _api.myStudies(status: StudyStatus.pending);
      setState(() {
        _studies = studies;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.availableStudies_loadFailed);
        _loading = false;
      });
    }
  }

  Future<void> _loadSlots() async {
    try {
      final profile = await _radiologistApi.myProfile();
      if (mounted) setState(() => _availableSlots = profile.slots);
    } catch (_) {
      // Best-effort — omit the header if this fails.
    }
  }

  Future<void> _claim(Study study) async {
    setState(() => _claiming.add(study.id));
    try {
      await _api.claim(study.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.availableStudies_claimedSuccess(study.patientName))),
        );
        // Open the claimed study's details right away; refresh the pool in
        // the background so the claimed study is gone when the user returns.
        final reload = _load();
        await context.push('/radiologist/studies/${study.id}');
        await reload;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extractApiErrorMessage(e,
                fallback: AppLocalizations.of(context)!.availableStudies_claimFailed)),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _claiming.remove(study.id));
    }
  }

  List<Study> get _filtered {
    var list = _studies ?? [];
    if (_modalityFilter != null) list = list.where((s) => s.modality == _modalityFilter).toList();
    if (_urgentOnly) list = list.where((s) => s.isUrgent).toList();
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((s) => (s.description ?? '').toLowerCase().contains(q)).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        if (_availableSlots != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 0),
            child: Text(l10n.availableStudies_slotsAvailable(_availableSlots!),
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, 8),
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: l10n.availableStudies_searchHint,
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: Text(l10n.availableStudies_urgentOnly),
                  selected: _urgentOnly,
                  onSelected: (v) => setState(() => _urgentOnly = v),
                  selectedColor: AppColors.danger.withValues(alpha: 0.25),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(l10n.availableStudies_allModalities),
                  selected: _modalityFilter == null,
                  onSelected: (_) => setState(() => _modalityFilter = null),
                ),
                for (final m in Modality.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8),
                    child: ChoiceChip(
                      label: Text(m.label(l10n)),
                      selected: _modalityFilter == m,
                      onSelected: (_) => setState(() => _modalityFilter = m),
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
                      onRefresh: () => withCacheBypass(_load),
                      child: _filtered.isEmpty
                          ? ListView(
                              children: [
                                const SizedBox(height: 80),
                                EmptyView(icon: Icons.inbox_outlined, title: l10n.availableStudies_noAvailableStudies),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(AppTheme.spacing),
                              itemCount: _filtered.length,
                              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                              itemBuilder: (context, index) {
                                final study = _filtered[index];
                                final claiming = _claiming.contains(study.id);
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    StudyCard(study: study),
                                    const SizedBox(height: 6),
                                    ElevatedButton(
                                      onPressed: claiming ? null : () => _claim(study),
                                      child: claiming
                                          ? const SizedBox(
                                              width: 18, height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                            )
                                          : Text(l10n.availableStudies_claim),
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
