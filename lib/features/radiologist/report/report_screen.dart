import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/report_privacy_notice.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/api/report_templates_api.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/constants/standard_report_templates.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/speech/dictation_controller.dart';
import '../../../core/widgets/dictation_panel.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../l10n/generated/app_localizations.dart';

/// The report-drafting/viewing screen for one study: create/edit/submit a
/// report, share it, bookmark the study for teaching, and open its doctor
/// consult thread.
///
/// With [embedded] true it renders just the form (no Scaffold/app bar) so the
/// DICOM viewer screen can show it beside the images; [onSubmitted] is then
/// called instead of popping the route after a successful submit.
class ReportScreen extends StatefulWidget {
  final String studyId;
  final bool embedded;
  final VoidCallback? onSubmitted;

  const ReportScreen({
    super.key,
    required this.studyId,
    this.embedded = false,
    this.onSubmitted,
  });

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
  bool _extractingTemplate = false;
  String? _reportId;
  String? _error;

  List<Consultation>? _consultations;
  String? _myRadiologistId;

  final _dictation = DictationController();
  bool _dictationLocaleSet = false;

  final _templatesApi = ReportTemplatesApi();
  List<ReportTemplate> _savedTemplates = const [];
  Study? _study;
  StandardReportTemplate _standard = standardReportTemplateFor(null);
  String _templateId = 'std';

  // Autosave (web saves a draft 1.5 s after the user stops typing).
  Timer? _autosaveTimer;
  Future<void> _saveChain = Future.value();
  String _lastSnapshot = '';
  bool _restoring = false;
  _DraftStatus _draftStatus = _DraftStatus.idle;

  @override
  void initState() {
    super.initState();
    for (final c in _controllers) {
      c.addListener(_onEdited);
    }
    _loadConsultations().then((_) => _restoreDraft());
    _loadStudyAndTemplates();
  }

  List<TextEditingController> get _controllers =>
      [_clinicalController, _findingsController, _impressionController, _recommendationController];

  String get _snapshot => _controllers.map((c) => c.text).join('\u0000');
  bool get _anyText => _controllers.any((c) => c.text.trim().isNotEmpty);

  Future<void> _loadStudyAndTemplates() async {
    try {
      final study = await _studiesApi.getById(widget.studyId);
      if (!mounted) return;
      setState(() {
        _study = study;
        _standard = standardReportTemplateFor(study.modalityRaw);
      });
    } catch (_) {/* hints fall back to the generic template */}
    try {
      final templates = await _templatesApi.list();
      if (mounted) setState(() => _savedTemplates = templates);
    } catch (_) {/* saved templates are optional */}
  }

  /// Re-opens the radiologist's existing draft for this study instead of
  /// starting a blank (and duplicate) one.
  Future<void> _restoreDraft() async {
    try {
      final reports = await _reportsApi.byStudy(widget.studyId);
      final mine = reports
          .where((r) =>
              r.status == ReportStatus.draft &&
              (_myRadiologistId == null || r.radiologistId == _myRadiologistId))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mine.isEmpty || !mounted || _anyText || _reportId != null) return;
      final draft = mine.first;
      final sections = ReportSections.parse(draft.content, impression: draft.impression);
      _restoring = true;
      _clinicalController.text = sections.clinicalInformation;
      _findingsController.text = sections.findings;
      _impressionController.text = sections.impression;
      _recommendationController.text = sections.recommendation;
      _restoring = false;
      _lastSnapshot = _snapshot;
      setState(() {
        _reportId = draft.id;
        _draftStatus = _DraftStatus.saved;
      });
    } catch (_) {
      _restoring = false;
    }
  }

  void _onEdited() {
    if (_restoring) return;
    final snap = _snapshot;
    if (snap == _lastSnapshot) return; // selection-only change
    if (!_anyText) return;
    if (_draftStatus != _DraftStatus.saving) setState(() => _draftStatus = _DraftStatus.saving);
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(const Duration(milliseconds: 1500), _saveDraft);
  }

  Future<void> _applyTemplate(String id) async {
    if (id == 'std') {
      setState(() => _templateId = id);
      return;
    }
    final template = _savedTemplates.where((t) => 'saved:${t.id}' == id).firstOrNull;
    if (template == null) return;
    if (_anyText) {
      final l10n = AppLocalizations.of(context)!;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.reportScreen_replaceTitle),
          content: Text(l10n.reportScreen_replaceBody),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.reportScreen_replace)),
          ],
        ),
      );
      if (ok != true) return;
    }
    final sections = ReportSections.parse(template.content ?? '', impression: template.impression);
    _clinicalController.text = sections.clinicalInformation;
    _findingsController.text = sections.findings;
    _impressionController.text = sections.impression;
    _recommendationController.text = sections.recommendation;
    if (mounted) setState(() => _templateId = id);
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_dictationLocaleSet) {
      _dictationLocaleSet = true;
      _dictation.setLocaleId(DictationController.localeIdFor(Localizations.localeOf(context)));
    }
  }

  /// Appends dictated text to a field, like the web form (blank line between
  /// paragraphs for long sections, single newline for short ones).
  void _appendDictation(TextEditingController c, String text, {String separator = '\n\n'}) {
    final prev = c.text.trimRight();
    c.text = prev.isEmpty ? text : '$prev$separator$text';
    c.selection = TextSelection.collapsed(offset: c.text.length);
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    for (final c in _controllers) {
      c.removeListener(_onEdited);
    }
    _dictation.dispose();
    _clinicalController.dispose();
    _findingsController.dispose();
    _impressionController.dispose();
    _recommendationController.dispose();
    super.dispose();
  }

  /// Serialised so an autosave and a manual save/submit never both create
  /// a new draft for the same study.
  Future<void> _saveDraft() {
    _autosaveTimer?.cancel();
    return _saveChain = _saveChain.then((_) => _doSave());
  }

  Future<void> _doSave() async {
    if (!mounted) return;
    setState(() => _saving = true);
    var ok = false;
    final snapshotAtSave = _snapshot;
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
      ok = true;
      _lastSnapshot = snapshotAtSave;
    } catch (_) {
      // Draft-save failures are non-blocking — the user can still submit.
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _draftStatus = ok ? _DraftStatus.saved : _DraftStatus.idle;
        });
      }
    }
  }

  /// Picks a PDF/DOCX/TXT file, has the backend extract its text and drops it
  /// into the Findings field (appended below anything already typed).
  Future<void> _uploadTemplate() async {
    final l10n = AppLocalizations.of(context)!;
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt'],
    );
    if (result.isEmpty || result.single.path == null) return;
    setState(() => _extractingTemplate = true);
    try {
      final text = await _reportsApi.extractTemplateText(result.single.path!);
      if (!mounted) return;
      setState(() {
        final existing = _findingsController.text.trim();
        _findingsController.text = existing.isEmpty ? text : '$existing\n\n$text';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extractApiErrorMessage(e, fallback: l10n.reportScreen_templateUploadFailed)),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _extractingTemplate = false);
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
    final l10n = AppLocalizations.of(context)!;
    if (_clinicalController.text.trim().isEmpty &&
        _findingsController.text.trim().isEmpty &&
        _impressionController.text.trim().isEmpty) {
      setState(() => _error = l10n.reportScreen_validationRequired);
      return;
    }
    setState(() => _error = null);
    if (await _showPreview(l10n)) await _performSubmit();
  }

  /// Read-only preview of the composed report, like the web's "Preview and
  /// submit" step. Resolves true when the radiologist confirms.
  Future<bool> _showPreview(AppLocalizations l10n) async {
    final entries = <(String, String)>[
      (l10n.reportScreen_clinicalHistory, _clinicalController.text.trim()),
      (l10n.reportScreen_findings, _findingsController.text.trim()),
      (l10n.reportScreen_impression, _impressionController.text.trim()),
      (l10n.reportScreen_recommendation, _recommendationController.text.trim()),
    ].where((e) => e.$2.isNotEmpty).toList();
    final study = _study;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppTheme.spacing),
                child: Text(l10n.reportScreen_previewTitle,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                  children: [
                    if (study != null) ...[
                      Text(study.patientName,
                          style: const TextStyle(
                              color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                      Text(study.modalityRaw,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      const SizedBox(height: 12),
                    ],
                    for (final e in entries) ...[
                      Text(e.$1.toUpperCase(),
                          style: const TextStyle(
                              color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(e.$2, style: const TextStyle(color: AppColors.textPrimary, fontSize: 14)),
                      const SizedBox(height: 14),
                    ],
                    if (_templateId == 'std')
                      Text(_standard.footer,
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 11, fontStyle: FontStyle.italic)),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppTheme.spacing),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(l10n.reportScreen_backToEditing),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(l10n.reportScreen_submitReport),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return result == true;
  }

  Future<void> _performSubmit() async {
    _autosaveTimer?.cancel();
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
      if (mounted) {
        if (widget.embedded) {
          widget.onSubmitted?.call();
        } else {
          Navigator.of(context).pop(true);
        }
      }
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.reportScreen_submitFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _templateButton(AppLocalizations l10n) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton.icon(
        onPressed: _extractingTemplate ? null : _uploadTemplate,
        icon: _extractingTemplate
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.upload_file_outlined, size: 18),
        label: Text(l10n.reportScreen_uploadTemplate),
      ),
    );
  }

  /// The scrollable form body, shared by the standalone screen and the
  /// embedded (split-viewer) layout.
  Widget _formList(AppLocalizations l10n, {double bottomInset = 0}) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.spacing,
        AppTheme.spacing,
        AppTheme.spacing,
        AppTheme.spacing + bottomInset,
      ),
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
        const ReportPrivacyNotice(),
        const SizedBox(height: 12),
        _templatePicker(l10n),
        if (_draftStatus != _DraftStatus.idle)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                _draftStatus == _DraftStatus.saving
                    ? l10n.reportScreen_savingDraft
                    : l10n.reportScreen_draftSaved,
                style: TextStyle(
                  color: _draftStatus == _DraftStatus.saving ? AppColors.textMuted : AppColors.success,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        DictationPanel(
          controller: _dictation,
          targets: [
            DictationInsertTarget(
              label: l10n.reportScreen_clinicalHistory,
              onInsert: (t) => _appendDictation(_clinicalController, t),
            ),
            DictationInsertTarget(
              label: l10n.reportScreen_findings,
              onInsert: (t) => _appendDictation(_findingsController, t),
            ),
            DictationInsertTarget(
              label: l10n.reportScreen_impression,
              onInsert: (t) => _appendDictation(_impressionController, t, separator: '\n'),
            ),
            DictationInsertTarget(
              label: l10n.reportScreen_recommendation,
              onInsert: (t) => _appendDictation(_recommendationController, t),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _templateButton(l10n),
        const SizedBox(height: 16),
        _sectionField(l10n.reportScreen_clinicalHistory, _clinicalController, l10n, hint: _standard.clinicalHint),
        const SizedBox(height: 16),
        _sectionField(l10n.reportScreen_findings, _findingsController, l10n, minLines: 5, hint: _standard.findingsHint),
        const SizedBox(height: 16),
        _sectionField(l10n.reportScreen_impression, _impressionController, l10n, minLines: 3, hint: _standard.impressionHint),
        const SizedBox(height: 16),
        _sectionField(l10n.reportScreen_recommendation, _recommendationController, l10n, hint: _standard.recommendationHint),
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
    );
  }

  List<Widget> _headerActions(AppLocalizations l10n) {
    return [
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
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (widget.embedded) {
      // Side-by-side with the viewer: a compact title row instead of an app
      // bar, and the keyboard inset handled here because the parent Scaffold
      // does not resize (that would shrink the WebView as well).
      return Material(
        color: AppColors.background,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppTheme.spacing, end: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.reportScreen_title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  ..._headerActions(l10n),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            Expanded(
              child: _formList(
                l10n,
                bottomInset: MediaQuery.of(context).viewInsets.bottom,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.reportScreen_title),
        actions: _headerActions(l10n),
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _formList(l10n)),
    );
  }

  Widget _templatePicker(AppLocalizations l10n) {
    return DropdownButtonFormField<String>(
      key: ValueKey('tpl-$_templateId-${_savedTemplates.length}-${_standard.id}'),
      initialValue: _templateId,
      isExpanded: true,
      dropdownColor: AppColors.surface,
      style: const TextStyle(color: AppColors.textPrimary),
      decoration: InputDecoration(labelText: l10n.reportScreen_template, isDense: true),
      items: [
        DropdownMenuItem(
            value: 'std', child: Text(_standard.title, overflow: TextOverflow.ellipsis)),
        for (final t in _savedTemplates)
          DropdownMenuItem(
            value: 'saved:${t.id}',
            child: Text('★ ${t.title} · ${t.modality}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) _applyTemplate(v);
      },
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

  Widget _sectionField(String label, TextEditingController controller, AppLocalizations l10n, {int minLines = 2, String? hint}) {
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
          decoration: InputDecoration(hintText: hint ?? l10n.reportScreen_enterDetailsHint),
        ),
      ],
    );
  }
}

enum _DraftStatus { idle, saving, saved }
