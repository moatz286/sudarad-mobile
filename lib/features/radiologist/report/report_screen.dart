import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/teaching_library_api.dart';
import '../../../core/models/report.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';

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

  final _clinicalController = TextEditingController();
  final _findingsController = TextEditingController();
  final _impressionController = TextEditingController();
  final _recommendationController = TextEditingController();

  bool _addToTeaching = false;
  bool _submitting = false;
  bool _saving = false;
  String? _reportId;
  String? _error;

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
      await Share.share(url);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to get consult link. Please try again.')),
        );
      }
    }
  }

  Future<void> _submit() async {
    if (_clinicalController.text.trim().isEmpty &&
        _findingsController.text.trim().isEmpty &&
        _impressionController.text.trim().isEmpty) {
      setState(() => _error = 'Please fill in at least the findings or impression');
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
      setState(() => _error = 'Failed to submit report. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Write Report'),
        actions: [
          if (_reportId != null)
            IconButton(
              onPressed: _shareConsultLink,
              icon: const Icon(Icons.qr_code_outlined),
              tooltip: 'Share consult link',
            ),
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else
            TextButton(onPressed: _saveDraft, child: const Text('Save draft')),
        ],
      ),
      body: ListView(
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
          _sectionField('Clinical History', _clinicalController),
          const SizedBox(height: 16),
          _sectionField('Findings', _findingsController, minLines: 5),
          const SizedBox(height: 16),
          _sectionField('Impression', _impressionController, minLines: 3),
          const SizedBox(height: 16),
          _sectionField('Recommendation', _recommendationController),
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
                const Expanded(
                  child: Text('Add to teaching library', style: TextStyle(color: AppColors.textPrimary)),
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
                : const Text('Submit report'),
          ),
        ],
      ),
    );
  }

  Widget _sectionField(String label, TextEditingController controller, {int minLines = 2}) {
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
          decoration: const InputDecoration(hintText: 'Enter details...'),
        ),
      ],
    );
  }
}
