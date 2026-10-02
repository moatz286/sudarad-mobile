import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/models/report.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Shared color mapping for a registrar report's approval state, used by
/// both this screen and [RegistrarCaseDetailScreen].
Color registrarApprovalColor(String? approval) {
  switch (approval) {
    case 'APPROVED':
      return AppColors.success;
    case 'REJECTED':
      return AppColors.danger;
    case 'PENDING':
      return AppColors.amber;
    default:
      return AppColors.textMuted;
  }
}

/// Localized label matching [registrarApprovalColor]'s states.
String registrarApprovalLabel(BuildContext context, String? approval) {
  final l10n = AppLocalizations.of(context)!;
  switch (approval) {
    case 'APPROVED':
      return l10n.registrarReports_approvedLabel;
    case 'REJECTED':
      return l10n.registrarReports_rejectedLabel;
    case 'PENDING':
      return l10n.registrarReports_pendingApprovalLabel;
    default:
      return l10n.registrarReports_awaitingSubmissionLabel;
  }
}

/// A registrar-authored report paired with its study, for list display.
class _RegistrarReportEntry {
  final Report report;
  final RegistrarCaseStudy study;

  _RegistrarReportEntry({required this.report, required this.study});
}

/// Lists reports the registrar has authored, with their approval status.
class RegistrarReportsScreen extends StatefulWidget {
  const RegistrarReportsScreen({super.key});

  @override
  State<RegistrarReportsScreen> createState() => _RegistrarReportsScreenState();
}

class _RegistrarReportsScreenState extends State<RegistrarReportsScreen> {
  final _registrarApi = RegistrarApi();
  final _reportsApi = ReportsApi();

  List<_RegistrarReportEntry>? _entries;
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
      final profile = await _registrarApi.getMyProfile();
      final cases = await _registrarApi.getMyCases();
      final reportLists = await Future.wait(
        cases.map((c) => _reportsApi.byStudy(c.studyId).catchError((_) => <Report>[])),
      );
      final entries = <_RegistrarReportEntry>[];
      for (var i = 0; i < cases.length; i++) {
        for (final report in reportLists[i]) {
          if (report.registrarId == profile.id) {
            entries.add(_RegistrarReportEntry(report: report, study: cases[i].study));
          }
        }
      }
      entries.sort((a, b) => b.report.createdAt.compareTo(a.report.createdAt));
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.registrarReports_loadError);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.registrarReports_title)),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final entries = _entries ?? [];
    if (entries.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(icon: Icons.description_outlined, title: l10n.registrarReports_emptyTitle),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final color = registrarApprovalColor(entry.report.specialistApproval);
          return InkWell(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            onTap: () => context.push('/registrar/cases/${entry.report.studyId}'),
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
                        child: Text(entry.study.modality ?? entry.study.patientName,
                            style: const TextStyle(
                                color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(registrarApprovalLabel(context, entry.report.specialistApproval),
                            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(entry.report.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  if (entry.report.specialistApproval == 'REJECTED' &&
                      entry.report.specialistApprovalNote != null &&
                      entry.report.specialistApprovalNote!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(l10n.registrarReports_feedbackLabel(entry.report.specialistApprovalNote!),
                        style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                  ],
                  const SizedBox(height: 6),
                  Text(KhartoumDateFormat.yMMMd().format(entry.report.createdAt),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
