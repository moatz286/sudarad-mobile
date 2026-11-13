import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/speech/dictation_controller.dart';
import '../../../core/widgets/dictation_panel.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../reports/registrar_reports_screen.dart' show registrarApprovalColor, registrarApprovalLabel;
import '../../../l10n/generated/app_localizations.dart';

/// Detail view of one assigned case: draft/submit a report for the
/// supervising specialist's approval, and view its current approval status.
class RegistrarCaseDetailScreen extends StatefulWidget {
  final String studyId;

  const RegistrarCaseDetailScreen({super.key, required this.studyId});

  @override
  State<RegistrarCaseDetailScreen> createState() => _RegistrarCaseDetailScreenState();
}

class _RegistrarCaseDetailScreenState extends State<RegistrarCaseDetailScreen> {
  final _studiesApi = StudiesApi();
  final _reportsApi = ReportsApi();
  final _contentController = TextEditingController();
  final _impressionController = TextEditingController();
  final _dictation = DictationController();
  bool _dictationLocaleSet = false;

  Study? _study;
  List<Report>? _reports;
  bool _loading = true;
  String? _error;
  bool _submitting = false;
  String? _submitError;
  bool _submitted = false;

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
        _studiesApi.getById(widget.studyId),
        _reportsApi.byStudy(widget.studyId),
      ]);
      setState(() {
        _study = results[0] as Study;
        _reports = results[1] as List<Report>;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.registrarCaseDetail_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    if (_contentController.text.trim().isEmpty) {
      setState(() => _submitError = l10n.registrarCaseDetail_findingsRequired);
      return;
    }
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      await _reportsApi.createRegistrar(
        studyId: widget.studyId,
        content: _contentController.text.trim(),
        impression: _impressionController.text.trim(),
      );
      if (mounted) setState(() => _submitted = true);
    } catch (_) {
      setState(() => _submitError = l10n.registrarCaseDetail_submitFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dictationLocaleSet) {
      _dictationLocaleSet = true;
      _dictation.setLocaleId(DictationController.localeIdFor(Localizations.localeOf(context)));
    }
  }

  void _appendDictation(TextEditingController c, String text, {String separator = '\n\n'}) {
    final prev = c.text.trimRight();
    c.text = prev.isEmpty ? text : '$prev$separator$text';
    c.selection = TextSelection.collapsed(offset: c.text.length);
  }

  @override
  void dispose() {
    _dictation.dispose();
    _contentController.dispose();
    _impressionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.registrarCaseDetail_title)),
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
    final study = _study!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                Row(
                  children: [
                    ModalityBadge(modality: study.modalityCode),
                    const SizedBox(width: 8),
                    StatusBadge.forStatus(study.status.toJson(), l10n),
                  ],
                ),
                const SizedBox(height: AppTheme.gap),
                Text(study.patientName,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(l10n.registrarCaseDetail_patientIdLabel(study.patientId.isNotEmpty ? study.patientId : '—'),
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.gap),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/registrar/viewer/${widget.studyId}'),
              icon: const Icon(Icons.image_outlined),
              label: Text(l10n.registrarCaseDetail_viewImages),
            ),
          ),
          if ((_reports ?? []).isNotEmpty) ...[
            const SizedBox(height: AppTheme.spacing),
            Text(l10n.registrarCaseDetail_existingReports,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            for (final report in _reports!)
              Container(
                margin: const EdgeInsets.only(bottom: AppTheme.gap),
                padding: const EdgeInsets.all(AppTheme.spacing),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (report.registrarId != null) ...[
                      Builder(builder: (context) {
                        final color = registrarApprovalColor(report.specialistApproval);
                        return Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(registrarApprovalLabel(context, report.specialistApproval),
                                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                    ],
                    Text(report.content, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    if (report.impression != null && report.impression!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(l10n.registrarCaseDetail_impressionLabel(report.impression!),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    ],
                    if (report.specialistApproval == 'REJECTED' &&
                        report.specialistApprovalNote != null &&
                        report.specialistApprovalNote!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(l10n.registrarCaseDetail_feedbackLabel(report.specialistApprovalNote!),
                          style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                    ],
                  ],
                ),
              ),
          ],
          const SizedBox(height: AppTheme.spacing),
          if (_submitted)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTheme.spacing),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline, color: AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(l10n.registrarCaseDetail_submittedForApproval,
                        style: const TextStyle(color: AppColors.success, fontSize: 13)),
                  ),
                ],
              ),
            )
          else ...[
            Text(l10n.registrarCaseDetail_writePreliminaryReport,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.12),
                border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                l10n.registrarCaseDetail_preliminaryNotice,
                style: const TextStyle(color: AppColors.amber, fontSize: 12),
              ),
            ),
            const SizedBox(height: AppTheme.gap),
            DictationPanel(
              controller: _dictation,
              targets: [
                DictationInsertTarget(
                  label: l10n.registrarCaseDetail_findingsLabel,
                  onInsert: (t) => _appendDictation(_contentController, t),
                ),
                DictationInsertTarget(
                  label: l10n.registrarCaseDetail_impressionOptionalLabel,
                  onInsert: (t) => _appendDictation(_impressionController, t, separator: '\n'),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _contentController,
              maxLines: 6,
              decoration: InputDecoration(labelText: l10n.registrarCaseDetail_findingsLabel),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _impressionController,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.registrarCaseDetail_impressionOptionalLabel),
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 8),
              Text(_submitError!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            const SizedBox(height: AppTheme.spacing),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting
                    ? l10n.registrarCaseDetail_submitting
                    : l10n.registrarCaseDetail_submitForApproval),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
