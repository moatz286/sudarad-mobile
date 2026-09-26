import 'package:flutter/material.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Form for requesting a new consultation: pick one of the radiologist's
/// own studies and a consulting radiologist, then send the request with a
/// message.
class NewConsultationScreen extends StatefulWidget {
  const NewConsultationScreen({super.key});

  @override
  State<NewConsultationScreen> createState() => _NewConsultationScreenState();
}

class _NewConsultationScreenState extends State<NewConsultationScreen> {
  final _studiesApi = StudiesApi();
  final _collabApi = CollaborationApi();
  final _messageController = TextEditingController();

  List<Study>? _studies;
  bool _studiesLoading = true;
  String? _studiesError;
  Study? _selectedStudy;

  List<ConsultationParty>? _consultants;
  bool _consultantsLoading = false;
  ConsultationParty? _selectedConsultant;

  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStudies();
  }

  Future<void> _loadStudies() async {
    setState(() {
      _studiesLoading = true;
      _studiesError = null;
    });
    try {
      final studies = await _studiesApi.myStudies();
      final active = studies
          .where((s) => s.status == StudyStatus.claimed || s.status == StudyStatus.inProgress)
          .toList();
      setState(() {
        _studies = active;
        _studiesLoading = false;
      });
    } catch (e) {
      setState(() {
        _studiesError = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.newConsultation_loadStudiesFailed);
        _studiesLoading = false;
      });
    }
  }

  Future<void> _selectStudy(Study study) async {
    setState(() {
      _selectedStudy = study;
      _consultants = null;
      _selectedConsultant = null;
      _consultantsLoading = true;
    });
    try {
      final consultants = await _collabApi.availableConsultants();
      setState(() {
        _consultants = consultants;
        _consultantsLoading = false;
      });
    } catch (_) {
      setState(() {
        _consultantsLoading = false;
        _error = AppLocalizations.of(context)!.newConsultation_loadConsultantsFailed;
      });
    }
  }

  Future<void> _send() async {
    final study = _selectedStudy;
    final consultant = _selectedConsultant;
    if (study == null || consultant == null) return;
    if (_messageController.text.trim().isEmpty) {
      setState(() => _error = AppLocalizations.of(context)!.newConsultation_messageRequired);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await _collabApi.requestConsultation(
        studyId: study.id,
        consultingRadiologistId: consultant.id,
        message: _messageController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      setState(() => _error = AppLocalizations.of(context)!.newConsultation_sendFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.newConsultation_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _studiesLoading
          ? const LoadingShimmerList()
          : _studiesError != null
              ? ErrorView(message: _studiesError!, onRetry: _loadStudies)
              : _buildBody(l10n)),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    final studies = _studies ?? [];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.newConsultation_step1ChooseStudy,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: AppTheme.gap),
          if (studies.isEmpty)
            Text(l10n.newConsultation_noActiveStudies,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: studies.map((s) {
                final selected = s.id == _selectedStudy?.id;
                return ChoiceChip(
                  label: Text('${s.modalityLabel(l10n)} · ${s.patientName}'),
                  selected: selected,
                  onSelected: (_) => _selectStudy(s),
                );
              }).toList(),
            ),
          if (_selectedStudy != null) ...[
            const SizedBox(height: AppTheme.spacing),
            Text(l10n.newConsultation_step2ChooseConsultant,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            if (_consultantsLoading)
              const Center(child: CircularProgressIndicator(color: AppColors.primary))
            else if ((_consultants ?? []).isEmpty)
              Text(l10n.newConsultation_noConsultantsFound,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _consultants!.map((c) {
                  final selected = c.id == _selectedConsultant?.id;
                  return ChoiceChip(
                    label: Text(c.name.isEmpty ? l10n.newConsultation_defaultRadiologistName : c.name),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedConsultant = c),
                  );
                }).toList(),
              ),
          ],
          if (_selectedConsultant != null) ...[
            const SizedBox(height: AppTheme.spacing),
            Text(l10n.newConsultation_step3Message,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _messageController,
              maxLines: 4,
              decoration: InputDecoration(hintText: l10n.newConsultation_messageHint),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ],
          if (_selectedConsultant != null) ...[
            const SizedBox(height: AppTheme.spacing),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitting ? null : _send,
                child: Text(_submitting ? l10n.newConsultation_sending : l10n.newConsultation_sendRequest),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
