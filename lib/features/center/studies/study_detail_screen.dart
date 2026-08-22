import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart' show Modality;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/payment_otp_dialog.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/api/payments_api.dart' show PaymentsApi;

class StudyDetailScreen extends StatefulWidget {
  final String studyId;

  const StudyDetailScreen({super.key, required this.studyId});

  @override
  State<StudyDetailScreen> createState() => _StudyDetailScreenState();
}

class _StudyDetailScreenState extends State<StudyDetailScreen> {
  final _studiesApi = StudiesApi();
  final _reportsApi = ReportsApi();
  final _paymentsApi = PaymentsApi();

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

  Future<void> _handlePayForStudy() async {
    final study = _study;
    if (study == null) return;
    final payment = await PaymentOtpDialog.show(
      context,
      title: 'Study Payment',
      amountLabel: 'Pay SDG ${study.price} for study ${study.studyInstanceUID}.',
      onInitiate: (accountId) => _paymentsApi.initiateStudyPayment(study.id, accountId),
    );
    if (payment != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment successful')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Study Details'),
        actions: [
          if (_study != null) ...[
            IconButton(
              tooltip: 'Edit',
              onPressed: _editStudy,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete',
              onPressed: _deleteStudy,
              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
            ),
          ],
        ],
      ),
      body: _loading
          ? const LoadingShimmerList(itemCount: 3)
          : _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : _buildBody(),
    );
  }

  Future<void> _editStudy() async {
    final study = _study!;
    final nameController = TextEditingController(text: study.patientName);
    final idController = TextEditingController(text: study.patientId);
    final ageController = TextEditingController(
      text: study.patientAge?.toString() ?? '',
    );
    final descController = TextEditingController(text: study.description ?? '');
    String? gender = study.patientGender;
    var modality = study.modality;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.cardRadius),
        ),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: AppTheme.spacing,
            right: AppTheme.spacing,
            top: AppTheme.spacing,
            bottom:
                MediaQuery.of(sheetContext).viewInsets.bottom +
                AppTheme.spacing,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Edit study',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Patient name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: idController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Patient ID'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ageController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Age'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: gender,
                      dropdownColor: AppColors.surface,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: const InputDecoration(labelText: 'Gender'),
                      items: const [
                        DropdownMenuItem(value: 'MALE', child: Text('Male')),
                        DropdownMenuItem(
                          value: 'FEMALE',
                          child: Text('Female'),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() => gender = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: Modality.values.map((m) {
                  final selected = modality == m;
                  return ChoiceChip(
                    label: Text(m.label),
                    selected: selected,
                    onSelected: (_) => setSheetState(() => modality = m),
                    selectedColor: AppColors.primary.withValues(alpha: 0.25),
                    labelStyle: TextStyle(
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                maxLines: 2,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: const InputDecoration(labelText: 'Description'),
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
      ),
    );

    if (saved != true || !mounted) return;

    // Optimistic update: reflect the edit immediately and close the sheet,
    // then persist in the background — rolling back if the save fails.
    final previous = _study!;
    final optimistic = previous.copyWith(
      patientName: nameController.text.trim(),
      patientId: idController.text.trim(),
      patientAge: int.tryParse(ageController.text.trim()),
      patientGender: gender,
      modality: modality,
      description: descController.text.trim().isEmpty
          ? null
          : descController.text.trim(),
    );
    setState(() => _study = optimistic);

    try {
      final updated = await _studiesApi.update(
        widget.studyId,
        patientName: optimistic.patientName,
        patientId: optimistic.patientId,
        patientAge: optimistic.patientAge,
        patientGender: optimistic.patientGender,
        description: optimistic.description,
        modality: optimistic.modality,
      );
      if (mounted) setState(() => _study = updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _study = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Failed to save changes'),
          ),
        ),
      );
    }
  }

  Future<void> _deleteStudy() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Delete study?'),
        content: const Text(
          'This permanently deletes the study, its DICOM images, and any linked reports. This cannot be undone.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _studiesApi.deleteStudy(widget.studyId);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(e, fallback: 'Failed to delete study'),
          ),
        ),
      );
    }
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
          _row(
            'Age / Gender',
            '${study.patientAge ?? '—'} / ${study.patientGender ?? '—'}',
          ),
          _row('Description', study.description ?? '—'),
          _row('Price', 'SDG ${study.price}'),
          if (study.deadline != null)
            _row('Deadline', dateFormat.format(study.deadline!)),
          _row('Created', dateFormat.format(study.createdAt)),
        ]),
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => context.push('/center/viewer/${study.id}'),
              icon: const Icon(Icons.image_outlined),
              label: const Text('View Images'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _handlePayForStudy,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Pay for Study'),
            ),
          ],
        ),
        if (_report != null) ...[
          const SizedBox(height: 12),
          _card('Report (v${_report!.version})', [
            _row('Status', _report!.status.name.toUpperCase()),
            const SizedBox(height: 8),
            Text(
              _report!.content,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
            if (_report!.impression != null) ...[
              const SizedBox(height: 8),
              const Text(
                'Impression',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _report!.impression!,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                ),
              ),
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
}
