import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../reports/registrar_reports_screen.dart' show registrarApprovalColor, registrarApprovalLabel;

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
        _error = friendlyErrorMessage(e, fallback: 'Failed to load case');
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_contentController.text.trim().isEmpty) {
      setState(() => _submitError = 'Please enter your findings.');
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
      setState(() => _submitError = 'Failed to submit. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _impressionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Case Detail')),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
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
                    StatusBadge.forStatus(study.status.toJson()),
                  ],
                ),
                const SizedBox(height: AppTheme.gap),
                Text(study.patientName,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('ID: ${study.patientId.isNotEmpty ? study.patientId : '—'}',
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
              label: const Text('View Images'),
            ),
          ),
          if ((_reports ?? []).isNotEmpty) ...[
            const SizedBox(height: AppTheme.spacing),
            const Text('Existing Reports',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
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
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(registrarApprovalLabel(report.specialistApproval),
                                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                    ],
                    Text(report.content, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    if (report.impression != null && report.impression!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Impression: ${report.impression}',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    ],
                    if (report.specialistApproval == 'REJECTED' &&
                        report.specialistApprovalNote != null &&
                        report.specialistApprovalNote!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Feedback: ${report.specialistApprovalNote}',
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
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline, color: AppColors.success),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Submitted for your specialist\'s approval.',
                        style: TextStyle(color: AppColors.success, fontSize: 13)),
                  ),
                ],
              ),
            )
          else ...[
            const Text('Write Preliminary Report',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.12),
                border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Your report will be submitted as a preliminary report pending your specialist\'s approval.',
                style: TextStyle(color: AppColors.amber, fontSize: 12),
              ),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _contentController,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Findings *'),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _impressionController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Impression (optional)'),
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
                child: Text(_submitting ? 'Submitting...' : 'Submit for Approval'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
