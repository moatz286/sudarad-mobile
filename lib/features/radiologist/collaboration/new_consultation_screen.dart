import 'package:flutter/material.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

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
        _studiesError = friendlyErrorMessage(e, fallback: 'Failed to load your studies');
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
        _error = 'Failed to load available consultants';
      });
    }
  }

  Future<void> _send() async {
    final study = _selectedStudy;
    final consultant = _selectedConsultant;
    if (study == null || consultant == null) return;
    if (_messageController.text.trim().isEmpty) {
      setState(() => _error = 'Please describe what you need help with.');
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
      setState(() => _error = 'Failed to send request. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Request Consultation')),
      body: _studiesLoading
          ? const LoadingShimmerList()
          : _studiesError != null
              ? ErrorView(message: _studiesError!, onRetry: _loadStudies)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final studies = _studies ?? [];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('1. Choose a study',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: AppTheme.gap),
          if (studies.isEmpty)
            const Text('No active studies to consult on.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13))
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: studies.map((s) {
                final selected = s.id == _selectedStudy?.id;
                return ChoiceChip(
                  label: Text('${s.modalityLabel} · ${s.patientName}'),
                  selected: selected,
                  onSelected: (_) => _selectStudy(s),
                );
              }).toList(),
            ),
          if (_selectedStudy != null) ...[
            const SizedBox(height: AppTheme.spacing),
            const Text('2. Choose a consultant',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            if (_consultantsLoading)
              const Center(child: CircularProgressIndicator(color: AppColors.primary))
            else if ((_consultants ?? []).isEmpty)
              const Text('No available consultants found.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13))
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _consultants!.map((c) {
                  final selected = c.id == _selectedConsultant?.id;
                  return ChoiceChip(
                    label: Text(c.name.isEmpty ? 'Radiologist' : c.name),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedConsultant = c),
                  );
                }).toList(),
              ),
          ],
          if (_selectedConsultant != null) ...[
            const SizedBox(height: AppTheme.spacing),
            const Text('3. Message',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: AppTheme.gap),
            TextField(
              controller: _messageController,
              maxLines: 4,
              decoration: const InputDecoration(hintText: 'What would you like a second opinion on?'),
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
                child: Text(_submitting ? 'Sending...' : 'Send Request'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
