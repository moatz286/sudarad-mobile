import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/khartoum_time.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// A radiologist's read-only summary of one study (patient, modality,
/// description, status, deadline). Opened right after claiming a study and
/// when tapping a study in "My studies" — the DICOM viewer (with the report
/// form beside it) is one tap away via the "Open viewer" button, instead of
/// being launched immediately.
///
/// The study's total price is deliberately not shown: radiologists only ever
/// see their own share.
class RadiologistStudyDetailScreen extends StatefulWidget {
  final String studyId;

  const RadiologistStudyDetailScreen({super.key, required this.studyId});

  @override
  State<RadiologistStudyDetailScreen> createState() =>
      _RadiologistStudyDetailScreenState();
}

class _RadiologistStudyDetailScreenState
    extends State<RadiologistStudyDetailScreen> {
  final _api = StudiesApi();
  Study? _study;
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
      final study = await _api.getById(widget.studyId);
      if (!mounted) return;
      setState(() {
        _study = study;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(
          e,
          fallback: AppLocalizations.of(context)!.radStudyDetail_loadFailed,
        );
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.radStudyDetail_title)),
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList()
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : _buildContent(l10n, _study!),
      ),
    );
  }

  Widget _buildContent(AppLocalizations l10n, Study study) {
    final ageGender = [
      if (study.patientAge != null) '${study.patientAge}',
      if (study.patientGender != null && study.patientGender!.isNotEmpty)
        study.patientGender!,
    ].join(' · ');
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        StudyCard(study: study),
        const SizedBox(height: AppTheme.gap),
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
              _row(l10n.radStudyDetail_patient, study.patientName),
              if (ageGender.isNotEmpty)
                _row(l10n.radStudyDetail_ageGender, ageGender),
              _row(l10n.radStudyDetail_modality, [
                study.modalityLabel(l10n),
                if (study.modalitySubtype != null &&
                    study.modalitySubtype!.isNotEmpty)
                  study.modalitySubtype!,
              ].join(' · ')),
              _row(l10n.radStudyDetail_status, study.status.label(l10n)),
              if (study.deadline != null)
                _row(
                  l10n.radStudyDetail_deadline,
                  KhartoumDateFormat('yMMMd, HH:mm').format(study.deadline!),
                ),
              if (study.isTumorCase)
                _row(l10n.radStudyDetail_tumorCase, l10n.radStudyDetail_yes),
              if (study.description != null && study.description!.isNotEmpty)
                _row(l10n.radStudyDetail_description, study.description!),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () => context.push('/radiologist/viewer/${study.id}'),
          icon: const Icon(Icons.visibility_outlined),
          label: Text(l10n.radStudyDetail_openViewer),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
