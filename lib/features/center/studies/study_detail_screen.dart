import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/reports_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/report.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart' show Modality, PatientIdType;
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/payment_otp_dialog.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/api/payments_api.dart' show PaymentsApi;
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: detail view of one study — its report (if any), payment
/// status/initiation, and a link into the read-only DICOM viewer.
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
  ReleaseStatus? _releaseStatus;
  bool _loading = true;
  String? _error;
  bool _revoking = false;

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
      final report = reports.isNotEmpty ? reports.last : null;
      // Best-effort, not awaited-into-the-main-error-path: a study with no
      // FINAL report yet (release requires one) 400s this, which would
      // otherwise mask the study/report data that loaded fine above.
      ReleaseStatus? releaseStatus;
      if (report?.status == ReportStatus.final_) {
        try {
          releaseStatus = await _studiesApi.releaseStatus(widget.studyId);
        } catch (_) {
          // Leave null — the release card just doesn't render.
        }
      }
      setState(() {
        _study = study;
        _report = report;
        _releaseStatus = releaseStatus;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.studyDetail_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _handlePayForStudy() async {
    final study = _study;
    if (study == null) return;
    final l10n = AppLocalizations.of(context)!;
    final payment = await PaymentOtpDialog.show(
      context,
      title: l10n.studyDetail_studyPaymentTitle,
      amountLabel: l10n.studyDetail_payAmountLabel(study.price.toString(), study.studyInstanceUID),
      askAccount: false,
      onSaveWallet: _paymentsApi.saveCenterWallet,
      onInitiateVerification: _paymentsApi.initiateWalletVerification,
      onInitiate: (_) => _paymentsApi.initiateStudyPayment(study.id),
    );
    if (payment != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.studyDetail_paymentSuccessful)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.studyDetail_title),
        actions: [
          if (_study != null) ...[
            IconButton(
              tooltip: l10n.common_edit,
              onPressed: _editStudy,
              icon: const Icon(Icons.edit_outlined),
            ),
            if (_study!.status != StudyStatus.completed && _study!.status != StudyStatus.cancelled)
              IconButton(
                tooltip: l10n.studyDetail_cancelStudy,
                onPressed: _cancelStudy,
                icon: const Icon(Icons.block_outlined, color: AppColors.amber),
              ),
            IconButton(
              tooltip: l10n.common_delete,
              onPressed: _deleteStudy,
              icon: const Icon(Icons.delete_outline, color: AppColors.danger),
            ),
          ],
        ],
      ),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList(itemCount: 3)
            : _error != null
            ? ErrorView(message: _error!, onRetry: _load)
            : _buildBody(),
      ),
    );
  }

  Future<void> _editStudy() async {
    final l10n = AppLocalizations.of(context)!;
    final study = _study!;
    final nameController = TextEditingController(text: study.patientName);
    final idController = TextEditingController(text: study.patientId);
    final ageController = TextEditingController(
      text: study.patientAge?.toString() ?? '',
    );
    final descController = TextEditingController(text: study.description ?? '');
    final guardianRelationshipController = TextEditingController(text: study.guardianRelationship ?? '');
    String? gender = study.patientGender;
    var modality = study.modality;
    var idType = study.patientIdType;
    String? guardianRelationshipError;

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
          padding: EdgeInsetsDirectional.only(
            start: AppTheme.spacing,
            end: AppTheme.spacing,
            top: AppTheme.spacing,
            bottom:
                MediaQuery.of(sheetContext).viewInsets.bottom +
                AppTheme.spacing,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.studyDetail_editStudyTitle,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(labelText: l10n.common_patientName),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: idController,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(labelText: l10n.common_patientId),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ageController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(labelText: l10n.common_age),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: gender,
                      dropdownColor: AppColors.surface,
                      style: const TextStyle(color: AppColors.textPrimary),
                      decoration: InputDecoration(labelText: l10n.common_gender),
                      items: [
                        DropdownMenuItem(value: 'MALE', child: Text(l10n.common_male)),
                        DropdownMenuItem(
                          value: 'FEMALE',
                          child: Text(l10n.common_female),
                        ),
                      ],
                      onChanged: (v) => setSheetState(() => gender = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PatientIdType>(
                initialValue: idType,
                dropdownColor: AppColors.surface,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(labelText: l10n.common_patientIdType),
                items: PatientIdType.values
                    .map((t) => DropdownMenuItem(value: t, child: Text(t.label(l10n))))
                    .toList(),
                onChanged: (v) => setSheetState(() => idType = v ?? PatientIdType.nationalId),
              ),
              if (idType == PatientIdType.guardianId) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: guardianRelationshipController,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: l10n.common_guardianRelationship,
                    errorText: guardianRelationshipError,
                  ),
                  onChanged: (_) {
                    if (guardianRelationshipError != null) {
                      setSheetState(() => guardianRelationshipError = null);
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: Modality.values.map((m) {
                  final selected = modality == m;
                  return ChoiceChip(
                    label: Text(m.label(l10n)),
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
                decoration: InputDecoration(labelText: l10n.common_description),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  if (idType == PatientIdType.guardianId &&
                      guardianRelationshipController.text.trim().isEmpty) {
                    setSheetState(() => guardianRelationshipError =
                        l10n.createStudyRequest_guardianRelationshipRequiredError);
                    return;
                  }
                  Navigator.of(sheetContext).pop(true);
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(l10n.common_saveChanges),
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
      patientIdType: idType,
      guardianRelationship: idType == PatientIdType.guardianId
          ? guardianRelationshipController.text.trim()
          : null,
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
        patientIdType: optimistic.patientIdType,
        guardianRelationship: optimistic.guardianRelationship,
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
            friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.common_failedToSaveChanges),
          ),
        ),
      );
    }
  }

  Future<void> _revokeRelease() async {
    final l10n = AppLocalizations.of(context)!;
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.studyDetail_revokeConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.studyDetail_revokeConfirmMessage, style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(hintText: l10n.studyDetail_cancelReasonHint),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(reasonController.text.trim()),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.studyDetail_revokeButton),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.length < 3 || !mounted) return;

    setState(() => _revoking = true);
    try {
      await _studiesApi.revokeRelease(widget.studyId, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.studyDetail_revokeSuccess)));
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.studyDetail_revokeFailed))));
      }
    } finally {
      if (mounted) setState(() => _revoking = false);
    }
  }

  Widget _releaseCard(ReleaseStatus release, AppLocalizations l10n, DateFormat dateFormat) {
    return Container(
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
              Icon(
                release.isReleased ? Icons.mark_email_read_rounded : Icons.mark_email_unread_outlined,
                color: release.isReleased ? AppColors.success : AppColors.textMuted,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(l10n.studyDetail_releaseTitle, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 8),
          _row(l10n.studyDetail_releaseStatusLabel, _releaseStatusLabel(release.status, l10n)),
          if (release.releasedAt != null) _row(l10n.studyDetail_releasedAtLabel, dateFormat.format(release.releasedAt!)),
          if (release.revokedAt != null) ...[
            _row(l10n.studyDetail_revokedAtLabel, dateFormat.format(release.revokedAt!)),
            if (release.revokeReason != null) _row(l10n.studyDetail_revokeReasonLabel, release.revokeReason!),
          ],
          if (release.isReleased) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: OutlinedButton(
                onPressed: _revoking ? null : _revokeRelease,
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.danger)),
                child: _revoking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.danger))
                    : Text(l10n.studyDetail_revokeButton),
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.studyDetail_releaseHint, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
            ),
        ],
      ),
    );
  }

  String _releaseStatusLabel(String status, AppLocalizations l10n) {
    switch (status) {
      case 'RELEASED':
        return l10n.studyDetail_releaseStatusReleased;
      case 'REVOKED':
        return l10n.studyDetail_releaseStatusRevoked;
      default:
        return l10n.studyDetail_releaseStatusNotReleased;
    }
  }

  Future<void> _cancelStudy() async {
    final l10n = AppLocalizations.of(context)!;
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.studyDetail_cancelConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.studyDetail_cancelConfirmMessage, style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(hintText: l10n.studyDetail_cancelReasonHint),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(reasonController.text.trim()),
            style: TextButton.styleFrom(foregroundColor: AppColors.amber),
            child: Text(l10n.studyDetail_cancelStudy),
          ),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || reason.length < 3 || !mounted) return;

    try {
      await _studiesApi.cancelStudy(widget.studyId, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.studyDetail_cancelSuccess)));
        await _load();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.studyDetail_cancelFailed))),
      );
    }
  }

  Future<void> _deleteStudy() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.studyDetail_deleteConfirmTitle),
        content: Text(
          l10n.studyDetail_deleteConfirmMessage,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.common_delete),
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
            friendlyErrorMessage(e, fallback: l10n.studyDetail_deleteError),
          ),
        ),
      );
    }
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final study = _study!;
    final dateFormat = KhartoumDateFormat('MMM d, yyyy • h:mm a');

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            ModalityBadge(modality: study.modalityCode),
            const SizedBox(width: 8),
            StatusBadge.forStatus(study.status.toJson(), l10n),
            if (study.isUrgent) ...[
              const SizedBox(width: 8),
              StatusBadge(label: l10n.studyDetail_urgentBadge, color: AppColors.danger),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _card(l10n.studyDetail_studyInfoTitle, [
          _row(l10n.common_studyUid, study.studyInstanceUID),
          _row(l10n.common_patientName, study.patientName),
          _row(l10n.common_patientId, study.patientId),
          _row(l10n.common_patientIdType, study.patientIdType.label(l10n)),
          if (study.patientIdType == PatientIdType.guardianId)
            _row(l10n.common_guardianRelationship, study.guardianRelationship ?? '—'),
          _row(
            l10n.studyDetail_ageGenderLabel,
            '${study.patientAge ?? '—'} / ${study.patientGender ?? '—'}',
          ),
          _row(l10n.common_description, study.description ?? '—'),
          _row(l10n.common_price, formatCurrency(context, study.price)),
          if (study.deadline != null)
            _row(l10n.studyDetail_deadlineLabel, dateFormat.format(study.deadline!)),
          _row(l10n.studyDetail_createdLabel, dateFormat.format(study.createdAt)),
        ]),
        if (_releaseStatus != null) ...[
          const SizedBox(height: 16),
          _releaseCard(_releaseStatus!, l10n, dateFormat),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => context.push('/center/viewer/${study.id}'),
              icon: const Icon(Icons.image_outlined),
              label: Text(l10n.common_viewImages),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _handlePayForStudy,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: Text(l10n.studyDetail_payForStudy),
            ),
          ],
        ),
        if (_report != null) ...[
          const SizedBox(height: 12),
          _card(l10n.studyDetail_reportVersionTitle(_report!.version), [
            _row(l10n.common_status, _report!.status.name.toUpperCase()),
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
              Text(
                l10n.studyDetail_impressionLabel,
                style: const TextStyle(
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
