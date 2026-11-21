import 'package:flutter/material.dart';
import '../../../core/api/payments_api.dart';
import '../../../core/api/second_opinion_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/payment_otp_dialog.dart';
import '../../radiologist/second_opinion/second_opinion_list_screen.dart' show secondOpinionStatusColor;
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: detail/action screen for one [SecondOpinion] request —
/// view its reason/questions/report, pay its fee, cancel it, or rate it once
/// completed. Layout mirrors the radiologist-side
/// SecondOpinionDetailScreen (same domain object, opposite role's actions).
class CenterSecondOpinionDetailScreen extends StatefulWidget {
  final SecondOpinion item;

  const CenterSecondOpinionDetailScreen({super.key, required this.item});

  @override
  State<CenterSecondOpinionDetailScreen> createState() => _CenterSecondOpinionDetailScreenState();
}

class _CenterSecondOpinionDetailScreenState extends State<CenterSecondOpinionDetailScreen> {
  final _api = SecondOpinionApi();
  final _paymentsApi = PaymentsApi();
  late SecondOpinion _item;
  bool _loading = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handlePay() async {
    final l10n = AppLocalizations.of(context)!;
    final payment = await PaymentOtpDialog.show(
      context,
      title: l10n.centerSecondOpinionDetail_pay,
      amountLabel: l10n.centerSecondOpinionDetail_payAmountLabel(_item.price!.toStringAsFixed(0)),
      askAccount: false,
      onSaveWallet: _paymentsApi.saveCenterWallet,
      onInitiateVerification: _paymentsApi.initiateWalletVerification,
      onInitiate: (_) => _paymentsApi.initiateSecondOpinionPayment(_item.id),
    );
    if (payment != null && mounted) {
      final updated = await _api.getById(_item.id);
      if (!mounted) return;
      setState(() => _item = updated);
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.studyDetail_paymentSuccessful)),
      );
    }
  }

  Future<void> _handleCancel() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.centerSecondOpinionDetail_cancelConfirmTitle),
        content: Text(l10n.centerSecondOpinionDetail_cancelConfirmMessage),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.common_cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.centerSecondOpinionDetail_cancel, style: const TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _loading = true);
    try {
      final updated = await _api.cancel(_item.id);
      if (mounted) setState(() => _item = updated);
      _changed = true;
    } catch (_) {
      if (mounted) _showError(AppLocalizations.of(context)!.centerSecondOpinionDetail_cancelFailed);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFeedbackSheet() async {
    final updated = await showModalBottomSheet<SecondOpinion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.cardRadius)),
      ),
      builder: (context) => _FeedbackSheet(item: _item),
    );
    if (updated != null && mounted) {
      setState(() => _item = updated);
      _changed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: Text(l10n.secondOpinionDetail_title)),
        // SafeArea: standalone pushed route (not inside RoleShell, which
        // already wraps its own body), so this screen's scrollable content
        // needs its own bottom inset to avoid a 3-button system nav bar on
        // edge-to-edge devices.
        body: SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(l10n),
              const SizedBox(height: AppTheme.spacing),
              if (_item.reason != null && _item.reason!.isNotEmpty) _buildSection(l10n.secondOpinionDetail_reasonLabel, _item.reason!),
              if (_item.specificQuestions != null && _item.specificQuestions!.isNotEmpty)
                _buildSection(l10n.secondOpinionDetail_specificQuestionsLabel, _item.specificQuestions!, italic: true),
              if (_item.report != null) _buildReport(l10n),
              const SizedBox(height: AppTheme.spacing * 1.5),
              _buildAction(l10n),
            ],
          ),
        )),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) {
    final statusColor = secondOpinionStatusColor(_item.status);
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
              Expanded(
                child: Text(_item.modality ?? l10n.secondOpinionDetail_defaultModalityLabel,
                    style: const TextStyle(
                        color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(_item.status,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (_item.assignedRadiologist != null && _item.assignedRadiologist!.name.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(l10n.secondOpinionList_assignedTo(_item.assignedRadiologist!.name),
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ],
          if (_item.price != null) ...[
            const SizedBox(height: 4),
            Text(l10n.secondOpinionDetail_offered(_item.price!.toStringAsFixed(0)),
                style: const TextStyle(color: AppColors.primary, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
          if (_item.expiresAt != null) ...[
            const SizedBox(height: 4),
            Text(
              _item.isExpired
                  ? l10n.secondOpinionDetail_expired
                  : l10n.secondOpinionDetail_expiresOn(KhartoumDateFormat.yMMMd().format(_item.expiresAt!)),
              style: TextStyle(
                  color: _item.isExpired ? AppColors.danger : AppColors.textMuted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(String title, String content, {bool italic = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.gap),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(content,
                style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontStyle: italic ? FontStyle.italic : FontStyle.normal)),
          ],
        ),
      ),
    );
  }

  Widget _buildReport(AppLocalizations l10n) {
    final report = _item.report!;
    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.gap),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppTheme.cardRadius - 4),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.secondOpinionDetail_submittedOpinion,
                style: const TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w700)),
            if (report.content != null) ...[
              const SizedBox(height: 6),
              Text(report.content!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            if (report.impression != null && report.impression!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(l10n.secondOpinionDetail_impressionLabel(report.impression!),
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            if (report.agreement != null) ...[
              const SizedBox(height: 6),
              Text(l10n.secondOpinionDetail_agreementLabel(report.agreement!),
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAction(AppLocalizations l10n) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.primary));

    final actions = <Widget>[];

    if (_item.needsPayment) {
      actions.add(SizedBox(
        width: double.infinity,
        child: ElevatedButton(onPressed: _handlePay, child: Text(l10n.centerSecondOpinionDetail_pay)),
      ));
    }

    if (_item.status == 'PENDING' || _item.status == 'ACCEPTED') {
      if (actions.isNotEmpty) actions.add(const SizedBox(height: AppTheme.gap));
      actions.add(SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: _handleCancel,
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.danger)),
          child: Text(l10n.centerSecondOpinionDetail_cancel),
        ),
      ));
    }

    if (_item.status == 'COMPLETED') {
      if (actions.isNotEmpty) actions.add(const SizedBox(height: AppTheme.gap));
      if (_item.requesterRating != null) {
        actions.add(Text(l10n.centerSecondOpinionDetail_rated(_item.requesterRating!),
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)));
      } else {
        actions.add(SizedBox(
          width: double.infinity,
          child: ElevatedButton(onPressed: _openFeedbackSheet, child: Text(l10n.centerSecondOpinionDetail_feedbackTitle)),
        ));
      }
    }

    if (actions.isEmpty) return const SizedBox.shrink();
    return Column(children: actions);
  }
}

class _FeedbackSheet extends StatefulWidget {
  final SecondOpinion item;

  const _FeedbackSheet({required this.item});

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _api = SecondOpinionApi();
  final _commentController = TextEditingController();
  int _rating = 5;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final updated = await _api.feedback(
        widget.item.id,
        rating: _rating,
        comment: _commentController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (_) {
      if (mounted) setState(() => _error = AppLocalizations.of(context)!.centerSecondOpinionDetail_feedbackFailed);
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.centerSecondOpinionDetail_feedbackTitle,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: AppTheme.spacing),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (i) {
              final starValue = i + 1;
              return IconButton(
                onPressed: () => setState(() => _rating = starValue),
                icon: Icon(
                  starValue <= _rating ? Icons.star_rounded : Icons.star_border_rounded,
                  color: AppColors.amber,
                  size: 32,
                ),
              );
            }),
          ),
          const SizedBox(height: AppTheme.gap),
          TextField(
            controller: _commentController,
            maxLines: 3,
            decoration: InputDecoration(labelText: l10n.centerSecondOpinionDetail_feedbackCommentLabel),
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
              child: Text(l10n.centerSecondOpinionDetail_feedbackSubmit),
            ),
          ),
        ],
      ),
    );
  }
}
