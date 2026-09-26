import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/models/report.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The report-drafting/viewing screen for one study: create/edit/submit a
/// report, share it, bookmark the study for teaching, and open its doctor
/// consult thread.
class ReportScreen extends StatefulWidget {
  final String studyId;

  const ReportScreen({super.key, required this.studyId});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _reportsApi = ReportsApi();
  final _studiesApi = StudiesApi();
  final _teachingApi = TeachingLibraryApi();
  final _doctorConsultApi = DoctorConsultApi();
  final _collaborationApi = CollaborationApi();
  final _radiologistApi = RadiologistApi();

  final _clinicalController = TextEditingController();
  final _findingsController = TextEditingController();
  final _impressionController = TextEditingController();
  final _recommendationController = TextEditingController();

  bool _addToTeaching = false;
  bool _submitting = false;
  bool _saving = false;
  String? _reportId;
  String? _error;

  List<Consultation>? _consultations;
  String? _myRadiologistId;

  @override
  void initState() {
    super.initState();
    _loadConsultations();
  }

  Future<void> _loadConsultations() async {
    try {
      final results = await Future.wait([
        _radiologistApi.myProfile(),
        _collaborationApi.studyConsultations(widget.studyId),
      ]);
      if (!mounted) return;
      setState(() {
        _myRadiologistId = (results[0] as RadiologistProfile).id;
        _consultations = results[1] as List<Consultation>;
      });
    } catch (_) {
      // Best-effort — the report form itself doesn't depend on this.
    }
  }

  Future<void> _openConsultation(Consultation c) async {
    await context.push('/radiologist/collaboration/${c.id}', extra: {
      'consultation': c,
      'myRadiologistId': _myRadiologistId,
    });
    _loadConsultations();
  }

  @override
  void dispose() {
    _clinicalController.dispose();
    _findingsController.dispose();
    _impressionController.dispose();
    _recommendationController.dispose();
    super.dispose();
  }

  Future<void> _saveDraft() async {
    setState(() => _saving = true);
    final sections = ReportSections(
      clinicalInformation: _clinicalController.text,
      findings: _findingsController.text,
      impression: _impressionController.text,
      recommendation: _recommendationController.text,
    );
    try {
      if (_reportId == null) {
        final report = await _reportsApi.create(
          studyId: widget.studyId,
          content: sections.toContent(),
          impression: _impressionController.text.trim(),
        );
        _reportId = report.id;
      } else {
        await _reportsApi.update(
          _reportId!,
          content: sections.toContent(),
          impression: _impressionController.text.trim(),
        );
      }
    } catch (_) {
      // Draft-save failures are non-blocking — the user can still submit.
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _shareConsultLink() async {
    if (_reportId == null) return;
    try {
      final url = await _doctorConsultApi.getConsultUrl(_reportId!);
      await SharePlus.instance.share(ShareParams(text: url));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.reportScreen_consultLinkFailed)),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_clinicalController.text.trim().isEmpty &&
        _findingsController.text.trim().isEmpty &&
        _impressionController.text.trim().isEmpty) {
      setState(() => _error = AppLocalizations.of(context)!.reportScreen_validationRequired);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await _saveDraft();
      if (_reportId != null) {
        await _reportsApi.submit(_reportId!);
      }
      if (_addToTeaching) {
        try {
          await _teachingApi.addFavorite(widget.studyId);
        } catch (_) {
          // Teaching-library add is best-effort; report submission already succeeded.
        }
      }
      try {
        await _studiesApi.complete(widget.studyId);
      } catch (_) {
        // Study may already be marked complete by the backend upon report finalization.
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.reportScreen_submitFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.reportScreen_title),
        actions: [
          if (_reportId != null)
            IconButton(
              onPressed: _shareConsultLink,
              icon: const Icon(Icons.qr_code_outlined),
              tooltip: l10n.reportScreen_shareConsultLinkTooltip,
            ),
          if (_saving)
            const Padding(
              padding: EdgeInsetsDirectional.only(end: 16),
              child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else
            TextButton(onPressed: _saveDraft, child: Text(l10n.reportScreen_saveDraft)),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
              ),
              child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ),
            const SizedBox(height: 16),
          ],
          if (_consultations != null && _consultations!.isNotEmpty) ...[
            _consultationsSection(l10n),
            const SizedBox(height: 20),
          ],
          _sectionField(l10n.reportScreen_clinicalHistory, _clinicalController, l10n),
          const SizedBox(height: 16),
          _sectionField(l10n.reportScreen_findings, _findingsController, l10n, minLines: 5),
          const SizedBox(height: 16),
          _sectionField(l10n.reportScreen_impression, _impressionController, l10n, minLines: 3),
          const SizedBox(height: 16),
          _sectionField(l10n.reportScreen_recommendation, _recommendationController, l10n),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(l10n.reportScreen_addToTeachingLibrary, style: const TextStyle(color: AppColors.textPrimary)),
                ),
                Switch(value: _addToTeaching, onChanged: (v) => setState(() => _addToTeaching = v)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: _submitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(l10n.reportScreen_submitReport),
          ),
        ],
      )),
    );
  }

  Widget _consultationsSection(AppLocalizations l10n) {
    final items = _consultations!;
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
          Text(l10n.reportScreen_consultationsTitle,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 10),
          ...items.map((c) {
            final isConsultant = c.consultingRadiologist.id == _myRadiologistId;
            final otherParty = isConsultant ? c.requestingRadiologist : c.consultingRadiologist;
            final statusColor = c.isResolved
                ? AppColors.success
                : (c.response != null && c.response!.isNotEmpty ? AppColors.primary : AppColors.amber);
            return InkWell(
              onTap: () => _openConsultation(c),
              borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(otherParty.name,
                          style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                    ),
                    const Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _sectionField(String label, TextEditingController controller, AppLocalizations l10n, {int minLines = 2}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          minLines: minLines,
          maxLines: minLines + 4,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: InputDecoration(hintText: l10n.reportScreen_enterDetailsHint),
        ),
      ],
    );
  }
}
