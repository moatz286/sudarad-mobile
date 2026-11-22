import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/confirm_action.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Detail view of one [StudyRequest]: its clinical info, linked study (if
/// any) and its report, and edit/cancel actions while still pending.
class StudyRequestDetailScreen extends StatefulWidget {
  final String requestId;

  const StudyRequestDetailScreen({super.key, required this.requestId});

  @override
  State<StudyRequestDetailScreen> createState() =>
      _StudyRequestDetailScreenState();
}

class _StudyRequestDetailScreenState extends State<StudyRequestDetailScreen> {
  final _requestsApi = StudyRequestsApi();
  final _studiesApi = StudiesApi();
  final _reportsApi = ReportsApi();

  StudyRequest? _request;
  Study? _study;
  Report? _report;
  bool _loading = true;
  String? _error;
  bool _cancelling = false;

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
      final request = await _requestsApi.getById(widget.requestId);
      Study? study;
      Report? report;
      if (request.studyId != null) {
        study = await _studiesApi.getById(request.studyId!);
        final reports = await _reportsApi.byStudy(request.studyId!);
        if (reports.isNotEmpty) report = reports.last;
      }
      setState(() {
        _request = request;
        _study = study;
        _report = report;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.studyRequestDetail_loadError,
        );
        _loading = false;
      });
    }
  }

  Future<void> _cancel() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await confirmAction(
      context,
      title: l10n.confirm_cancelRequestTitle,
      message: l10n.confirm_cancelRequestBody,
      confirmLabel: l10n.confirm_cancelRequestAction,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await _requestsApi.cancel(widget.requestId);
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.studyRequestDetail_cancelError)),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final canEdit = _request?.status == StudyRequestStatus.pending;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.studyRequestDetail_title),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: l10n.common_edit,
              onPressed: _editRequest,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList(itemCount: 4)
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _buildBody()),
    );
  }

  Future<void> _editRequest() async {
    final l10n = AppLocalizations.of(context)!;
    final request = _request!;
    final clinicalDataController = TextEditingController(
      text: request.clinicalData,
    );
    final clinicalQuestionController = TextEditingController(
      text: request.clinicalQuestion,
    );
    final notesController = TextEditingController(text: request.freeTextNotes);
    final priceController = TextEditingController(
      text: request.price?.toString() ?? '',
    );

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.cardRadius),
        ),
      ),
      builder: (sheetContext) => SingleChildScrollView(
        padding: EdgeInsetsDirectional.only(
          start: AppTheme.spacing,
          end: AppTheme.spacing,
          top: AppTheme.spacing,
          bottom:
              MediaQuery.of(sheetContext).viewInsets.bottom + AppTheme.spacing,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.studyRequestDetail_editTitle,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: clinicalDataController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_clinicalData),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: clinicalQuestionController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_clinicalQuestion),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_price),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_notes),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.of(sheetContext).pop(true),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(l10n.common_saveChanges),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) return;

    // Optimistic update: reflect the edit immediately and close the sheet,
    // then persist in the background — rolling back if the save fails.
    final previous = _request!;
    final accessionPrefix = previous.accessionCode != null
        ? '${previous.accessionCode} '
        : '';
    final newNotes = '$accessionPrefix${notesController.text.trim()}'.trim();
    final optimistic = previous.copyWith(
      clinicalData: clinicalDataController.text.trim(),
      clinicalQuestion: clinicalQuestionController.text.trim(),
      notes: newNotes,
      price: num.tryParse(priceController.text.trim()),
    );
    setState(() => _request = optimistic);

    try {
      final updated = await _requestsApi.update(
        widget.requestId,
        clinicalData: optimistic.clinicalData,
        clinicalQuestion: optimistic.clinicalQuestion,
        notes: optimistic.notes,
        price: optimistic.price,
      );
      if (mounted) setState(() => _request = updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _request = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.common_failedToSaveChanges),
          ),
        ),
      );
    }
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final request = _request!;
    final dateFormat = KhartoumDateFormat('MMM d, yyyy • h:mm a');

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            ModalityBadge(modality: request.modality.toJson()),
            const SizedBox(width: 8),
            StatusBadge.forStatus(request.status.toJson(), l10n),
          ],
        ),
        const SizedBox(height: 16),
        if (request.accessionCode != null) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              request.accessionCode!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.cyan,
                fontSize: 20,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        _card(l10n.common_patientInformation, [
          _row(l10n.studyRequestDetail_nameLabel, request.patientName),
          _row(l10n.common_patientId, request.patientId ?? '—'),
          _row(l10n.common_patientIdType, request.patientIdType.label(l10n)),
          if (request.patientIdType == PatientIdType.guardianId)
            _row(l10n.common_guardianRelationship, request.guardianRelationship ?? '—'),
          _row(l10n.common_age, request.patientAge?.toString() ?? '—'),
          _row(l10n.common_gender, request.patientGender ?? '—'),
        ]),
        const SizedBox(height: 12),
        _card(l10n.studyRequestDetail_clinicalDetailsTitle, [
          _row(l10n.common_clinicalData, request.clinicalData),
          _row(l10n.common_clinicalQuestion, request.clinicalQuestion),
          if (request.notes != null) _row(l10n.common_notes, request.notes!),
          _row(l10n.common_price, request.price != null ? formatCurrency(context, request.price!) : '—'),
        ]),
        if (request.patientDocUrl != null ||
            request.requestImageUrl != null) ...[
          const SizedBox(height: 12),
          _card(l10n.studyRequestDetail_attachmentsTitle, [
            if (request.patientDocUrl != null)
              _attachmentTile(l10n.common_patientIdDocument, request.patientDocUrl!),
            if (request.patientDocUrl != null &&
                request.requestImageUrl != null)
              const SizedBox(height: 10),
            if (request.requestImageUrl != null)
              _attachmentTile(
                l10n.studyRequestDetail_referralPrescriptionLabel,
                request.requestImageUrl!,
              ),
          ]),
        ],
        const SizedBox(height: 12),
        _card(l10n.studyRequestDetail_timelineTitle, [
          _timelineRow(
            l10n.studyRequestDetail_requestCreatedLabel,
            dateFormat.format(request.createdAt),
            done: true,
          ),
          _timelineRow(
            l10n.studyRequestDetail_dicomUploadedLabel,
            request.status != StudyRequestStatus.pending ? l10n.common_done : l10n.common_pending,
            done: request.status != StudyRequestStatus.pending,
          ),
          if (_study != null)
            _timelineRow(
              l10n.studyRequestDetail_reportLabel,
              _report != null
                  ? (_report!.status == ReportStatus.final_
                        ? l10n.studyRequestDetail_finalReportReady
                        : l10n.studyRequestDetail_draftReport)
                  : l10n.studyRequestDetail_notStarted,
              done: _report?.status == ReportStatus.final_,
            ),
        ]),
        if (_study != null) ...[
          const SizedBox(height: 12),
          _card(l10n.studyRequestDetail_linkedStudyTitle, [
            _row(l10n.common_studyUid, _study!.studyInstanceUID),
            _row(l10n.common_status, _study!.status.label(l10n)),
          ]),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () async {
              final changed = await context.push(
                '/center/studies/${_study!.id}',
              );
              if (changed == true && mounted) _load();
            },
            icon: const Icon(Icons.visibility_outlined),
            label: Text(l10n.studyRequestDetail_viewStudyDetails),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push('/center/viewer/${_study!.id}'),
            icon: const Icon(Icons.image_outlined),
            label: Text(l10n.common_viewImages),
          ),
        ],
        if (request.status == StudyRequestStatus.pending) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: _cancelling ? null : _cancel,
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            icon: _cancelling
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cancel_outlined),
            label: Text(l10n.studyRequestDetail_cancelRequestButton),
          ),
        ],
      ],
    );
  }

  Widget _card(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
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
            title,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _attachmentTile(String label, String url) {
    return GestureDetector(
      onTap: () => showDialog(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: InteractiveViewer(
            child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
          ),
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius - 6),
            child: CachedNetworkImage(
              imageUrl: url,
              width: 64,
              height: 64,
              fit: BoxFit.cover,
              placeholder: (context, _) =>
                  Container(width: 64, height: 64, color: AppColors.surfaceAlt),
              errorWidget: (context, _, _) => Container(
                width: 64,
                height: 64,
                color: AppColors.surfaceAlt,
                child: const Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
          const Icon(Icons.fullscreen_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }

  Widget _timelineRow(String label, String value, {required bool done}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 18,
            color: done ? AppColors.success : AppColors.textMuted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
