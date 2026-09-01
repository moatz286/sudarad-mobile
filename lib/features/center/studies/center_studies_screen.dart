import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/api/dio_client.dart';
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

/// Center-admin: lists every study belonging to the center, filterable by
/// status.
class CenterStudiesScreen extends ConsumerStatefulWidget {
  const CenterStudiesScreen({super.key});

  @override
  ConsumerState<CenterStudiesScreen> createState() =>
      _CenterStudiesScreenState();
}

class _CenterStudiesScreenState extends ConsumerState<CenterStudiesScreen> {
  final _api = StudiesApi();
  final _centersApi = CentersApi();
  List<Study>? _studies;
  bool _loading = true;
  String? _error;

  StudyStatus? _statusFilter;
  Modality? _modalityFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Resolve the center server-side (same as settings/pricing) rather than
      // trusting the JWT-decoded profile, which never carries medicalCenterId.
      final center = await _centersApi.myCenter();
      final studies = await _api.centerStudies(center.id);
      setState(() {
        _studies = studies;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.centerStudies_loadError);
        _loading = false;
      });
    }
  }

  List<Study> get _filtered {
    var list = _studies ?? [];
    if (_statusFilter != null) {
      list = list.where((s) => s.status == _statusFilter).toList();
    }
    if (_modalityFilter != null) {
      list = list.where((s) => s.modality == _modalityFilter).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.centerStudies_title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTheme.spacing,
              vertical: 8,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip(
                    l10n.centerStudies_allStatuses,
                    _statusFilter == null,
                    () => setState(() => _statusFilter = null),
                  ),
                  for (final status in StudyStatus.values)
                    _filterChip(
                      status.label(l10n),
                      _statusFilter == status,
                      () => setState(() => _statusFilter = status),
                    ),
                  const SizedBox(width: 8),
                  _filterChip(
                    l10n.centerStudies_allModalities,
                    _modalityFilter == null,
                    () => setState(() => _modalityFilter = null),
                  ),
                  for (final modality in Modality.values)
                    _filterChip(
                      modality.label(l10n),
                      _modalityFilter == modality,
                      () => setState(() => _modalityFilter = modality),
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
                              EmptyView(
                                icon: Icons.folder_off_outlined,
                                title: l10n.centerStudies_noStudiesFound,
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(AppTheme.spacing),
                            itemCount: _filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppTheme.gap),
                            itemBuilder: (context, index) {
                              final study = _filtered[index];
                              return StudyCard(
                                study: study,
                                onTap: () async {
                                  final changed = await context.push(
                                    '/center/studies/${study.id}',
                                  );
                                  if (changed == true) _load();
                                },
                              );
                            },
                          ),
                  ),
          ),
        ],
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
        labelStyle: TextStyle(
          color: selected ? AppColors.primary : AppColors.textSecondary,
          fontSize: 12,
        ),
      ),
    );
  }
}
