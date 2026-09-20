import 'package:flutter/material.dart';
import '../../../core/api/second_opinion_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Center-admin: form to request a paid second opinion on a study, shown as
/// a bottom sheet from a completed report's row. Mirrors
/// sudarad-frontend's ReportsPage.tsx `SecondOpinionModal`.
class RequestSecondOpinionSheet extends StatefulWidget {
  final String studyId;
  final String? originalReportId;

  const RequestSecondOpinionSheet({super.key, required this.studyId, this.originalReportId});

  /// Shows the sheet; resolves to the created [SecondOpinion] on success, or
  /// null if the user cancelled without submitting.
  static Future<SecondOpinion?> show(
    BuildContext context, {
    required String studyId,
    String? originalReportId,
  }) {
    return showModalBottomSheet<SecondOpinion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.cardRadius)),
      ),
      builder: (_) => RequestSecondOpinionSheet(studyId: studyId, originalReportId: originalReportId),
    );
  }

  @override
  State<RequestSecondOpinionSheet> createState() => _RequestSecondOpinionSheetState();
}

class _RequestSecondOpinionSheetState extends State<RequestSecondOpinionSheet> {
  final _api = SecondOpinionApi();
  final _reasonController = TextEditingController();
  final _questionsController = TextEditingController();
  final _priceController = TextEditingController();
  String _priority = 'NORMAL';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    _questionsController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await _api.request(
        studyId: widget.studyId,
        originalReportId: widget.originalReportId,
        reason: _reasonController.text.trim(),
        specificQuestions: _questionsController.text.trim(),
        priority: _priority,
        offeredPrice: double.tryParse(_priceController.text.trim()),
      );
      if (mounted) Navigator.of(context).pop(created);
    } catch (_) {
      if (mounted) setState(() => _error = AppLocalizations.of(context)!.requestSecondOpinion_failed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppTheme.spacing, AppTheme.spacing, AppTheme.spacing, MediaQuery.of(context).viewInsets.bottom + AppTheme.spacing),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.requestSecondOpinion_title,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: AppTheme.spacing),
            TextField(
              controller: _reasonController,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.secondOpinionDetail_reasonLabel),
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _questionsController,
              maxLines: 2,
              decoration: InputDecoration(labelText: l10n.secondOpinionDetail_specificQuestionsLabel),
            ),
            const SizedBox(height: AppTheme.gap),
            Text(l10n.requestSecondOpinion_priorityLabel,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: Text(l10n.requestSecondOpinion_priorityNormal),
                    selected: _priority == 'NORMAL',
                    onSelected: (_) => setState(() => _priority = 'NORMAL'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: Text(l10n.requestSecondOpinion_priorityUrgent),
                    selected: _priority == 'URGENT',
                    onSelected: (_) => setState(() => _priority = 'URGENT'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _priceController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l10n.requestSecondOpinion_priceLabel),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ],
            const SizedBox(height: AppTheme.spacing),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? l10n.requestSecondOpinion_sending : l10n.requestSecondOpinion_submit),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
