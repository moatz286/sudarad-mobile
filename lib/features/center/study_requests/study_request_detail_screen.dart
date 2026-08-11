import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';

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
          fallback: 'Failed to load study request',
        );
        _loading = false;
      });
    }
  }

  Future<void> _cancel() async {
    setState(() => _cancelling = true);
    try {
      await _requestsApi.cancel(widget.requestId);
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to cancel request')),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = _request?.status == StudyRequestStatus.pending;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Study Request'),
        actions: [
          if (canEdit)
            IconButton(
              tooltip: 'Edit',
              onPressed: _editRequest,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: _loading
          ? const LoadingShimmerList(itemCount: 4)
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _buildBody(),
    );
  }

  Future<void> _editRequest() async {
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
        padding: EdgeInsets.only(
          left: AppTheme.spacing,
          right: AppTheme.spacing,
          top: AppTheme.spacing,
          bottom:
              MediaQuery.of(sheetContext).viewInsets.bottom + AppTheme.spacing,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit study request',
              style: TextStyle(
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
              decoration: const InputDecoration(labelText: 'Clinical data'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: clinicalQuestionController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Clinical question'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Price'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.of(sheetContext).pop(true),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('Save changes'),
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
            friendlyErrorMessage(e, fallback: 'Failed to save changes'),
          ),
        ),
      );
    }
  }

  Widget _buildBody() {
    final request = _request!;
    final dateFormat = DateFormat('MMM d, yyyy • h:mm a');

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            ModalityBadge(modality: request.modality.toJson()),
            const SizedBox(width: 8),
            StatusBadge.forStatus(request.status.toJson()),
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
        _card('Patient information', [
          _row('Name', request.patientName),
          _row('Patient ID', request.patientId ?? '—'),
          _row('Age', request.patientAge?.toString() ?? '—'),
          _row('Gender', request.patientGender ?? '—'),
        ]),
        const SizedBox(height: 12),
        _card('Clinical details', [
          _row('Clinical data', request.clinicalData),
          _row('Clinical question', request.clinicalQuestion),
          if (request.notes != null) _row('Notes', request.notes!),
          _row('Price', request.price != null ? 'SDG ${request.price}' : '—'),
        ]),
        if (request.patientDocUrl != null ||
            request.requestImageUrl != null) ...[
          const SizedBox(height: 12),
          _card('Attachments', [
            if (request.patientDocUrl != null)
              _attachmentTile('Patient ID document', request.patientDocUrl!),
            if (request.patientDocUrl != null &&
                request.requestImageUrl != null)
              const SizedBox(height: 10),
            if (request.requestImageUrl != null)
              _attachmentTile(
                'Referral / prescription',
                request.requestImageUrl!,
              ),
          ]),
        ],
        const SizedBox(height: 12),
        _card('Timeline', [
          _timelineRow(
            'Request created',
            dateFormat.format(request.createdAt),
            done: true,
          ),
          _timelineRow(
            'DICOM uploaded',
            request.status != StudyRequestStatus.pending ? 'Done' : 'Pending',
            done: request.status != StudyRequestStatus.pending,
          ),
          if (_study != null)
            _timelineRow(
              'Report',
              _report != null
                  ? (_report!.status == ReportStatus.final_
                        ? 'Final report ready'
                        : 'Draft report')
                  : 'Not started',
              done: _report?.status == ReportStatus.final_,
            ),
        ]),
        if (_study != null) ...[
          const SizedBox(height: 12),
          _card('Linked DICOM study', [
            _row('Study UID', _study!.studyInstanceUID),
            _row('Status', _study!.status.label),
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
            label: const Text('View study details'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push('/center/viewer/${_study!.id}'),
            icon: const Icon(Icons.image_outlined),
            label: const Text('View Images'),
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
            label: const Text('Cancel request'),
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
              errorWidget: (context, _, __) => Container(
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
