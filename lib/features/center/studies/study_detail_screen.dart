import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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

class StudyDetailScreen extends StatefulWidget {
  final String studyId;

  const StudyDetailScreen({super.key, required this.studyId});

  @override
  State<StudyDetailScreen> createState() => _StudyDetailScreenState();
}

class _StudyDetailScreenState extends State<StudyDetailScreen> {
  final _studiesApi = StudiesApi();
  final _reportsApi = ReportsApi();

  Study? _study;
  Report? _report;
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
      final study = await _studiesApi.getById(widget.studyId);
      final reports = await _reportsApi.byStudy(widget.studyId);
      setState(() {
        _study = study;
        _report = reports.isNotEmpty ? reports.last : null;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: 'Failed to load study');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Study Details')),
      body: _loading
          ? const LoadingShimmerList(itemCount: 3)
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final study = _study!;
    final dateFormat = DateFormat('MMM d, yyyy • h:mm a');

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            ModalityBadge(modality: study.modalityCode),
            const SizedBox(width: 8),
            StatusBadge.forStatus(study.status.toJson()),
            if (study.isUrgent) ...[
              const SizedBox(width: 8),
              const StatusBadge(label: 'Urgent', color: AppColors.danger),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _card('Study information', [
          _row('Study UID', study.studyInstanceUID),
          _row('Patient name', study.patientName),
          _row('Patient ID', study.patientId),
          _row('Age / Gender', '${study.patientAge ?? '—'} / ${study.patientGender ?? '—'}'),
          _row('Description', study.description ?? '—'),
          _row('Price', 'SDG ${study.price}'),
          if (study.deadline != null) _row('Deadline', dateFormat.format(study.deadline!)),
          _row('Created', dateFormat.format(study.createdAt)),
        ]),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.push('/center/viewer/${study.id}'),
          icon: const Icon(Icons.image_outlined),
          label: const Text('View Images'),
        ),
        if (_report != null) ...[
          const SizedBox(height: 12),
          _card('Report (v${_report!.version})', [
            _row('Status', _report!.status.name.toUpperCase()),
            const SizedBox(height: 8),
            Text(_report!.content, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
            if (_report!.impression != null) ...[
              const SizedBox(height: 8),
              const Text('Impression', style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(_report!.impression!, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
            ],
          ]),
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
          Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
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
            child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ),
          Expanded(child: Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13))),
        ],
      ),
    );
  }
}
