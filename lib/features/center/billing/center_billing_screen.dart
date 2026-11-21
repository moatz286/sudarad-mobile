import 'package:flutter/material.dart';
import '../../../core/api/billing_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/payments_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/payment_otp_dialog.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: the center's prepaid billing account — balance, plan
/// status, top-up, and ledger history. See `docs`/backend `billing` module;
/// centers not on a plan stay on legacy pay-per-study (paid per
/// `/payments/study/initiate`, in [StudyDetailScreen], not here).
class CenterBillingScreen extends StatefulWidget {
  const CenterBillingScreen({super.key});

  @override
  State<CenterBillingScreen> createState() => _CenterBillingScreenState();
}

class _CenterBillingScreenState extends State<CenterBillingScreen> {
  final _billingApi = BillingApi();
  final _paymentsApi = PaymentsApi();
  BillingAccount? _account;
  List<LedgerEntry> _ledger = [];
  int _ledgerPage = 1;
  int _ledgerTotalPages = 1;
  bool _loading = true;
  bool _loadingMoreLedger = false;
  String? _error;
  bool _requestingPlan = false;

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
      final results = await Future.wait([_billingApi.myAccount(), _billingApi.myLedger()]);
      if (!mounted) return;
      final ledgerPage = results[1] as LedgerPage;
      setState(() {
        _account = results[0] as BillingAccount;
        _ledger = ledgerPage.data;
        _ledgerPage = ledgerPage.page;
        _ledgerTotalPages = ledgerPage.totalPages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.centerBilling_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _loadMoreLedger() async {
    if (_ledgerPage >= _ledgerTotalPages || _loadingMoreLedger) return;
    setState(() => _loadingMoreLedger = true);
    try {
      final page = await _billingApi.myLedger(page: _ledgerPage + 1);
      if (!mounted) return;
      setState(() {
        _ledger = [..._ledger, ...page.data];
        _ledgerPage = page.page;
        _ledgerTotalPages = page.totalPages;
      });
    } catch (_) {
      // Best-effort — the loaded page (or subsequent retries) is all this needs.
    } finally {
      if (mounted) setState(() => _loadingMoreLedger = false);
    }
  }

  Future<void> _choosePlan() async {
    final l10n = AppLocalizations.of(context)!;
    final period = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.centerBilling_choosePlanTitle, style: const TextStyle(color: AppColors.textPrimary)),
        children: [
          for (final days in kBillingPeriodOptions)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(days),
              child: Text(l10n.centerBilling_planDaysOption(days), style: const TextStyle(color: AppColors.textPrimary)),
            ),
        ],
      ),
    );
    if (period == null || !mounted) return;

    setState(() => _requestingPlan = true);
    try {
      await _billingApi.requestPlan(period);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.centerBilling_planRequestSuccess)));
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e, fallback: l10n.centerBilling_planRequestFailed))));
      }
    } finally {
      if (mounted) setState(() => _requestingPlan = false);
    }
  }

  Future<void> _topUp() async {
    final l10n = AppLocalizations.of(context)!;
    final account = _account;
    final amountController = TextEditingController(
      text: account != null && account.amountDue > 0 ? account.amountDue.toStringAsFixed(0) : '',
    );
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.centerBilling_topUpTitle, style: const TextStyle(color: AppColors.textPrimary)),
        content: TextField(
          controller: amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: InputDecoration(labelText: l10n.centerBilling_topUpAmountLabel),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(double.tryParse(amountController.text.trim())),
            child: Text(l10n.common_continue),
          ),
        ],
      ),
    );
    if (amount == null || amount <= 0 || !mounted) return;

    final payment = await PaymentOtpDialog.show(
      context,
      title: l10n.centerBilling_topUpTitle,
      amountLabel: l10n.centerBilling_topUpAmountLabel2(formatCurrency(context, amount)),
      askAccount: false,
      onSaveWallet: _paymentsApi.saveCenterWallet,
      onInitiateVerification: _paymentsApi.initiateWalletVerification,
      onInitiate: (_) => _paymentsApi.initiateCenterTopup(amount),
    );
    if (payment != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.centerBilling_topUpSuccess)));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.centerBilling_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList()
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(onRefresh: () => withCacheBypass(_load), child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final account = _account!;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        if (account.uploadsBlocked)
          Container(
            margin: const EdgeInsets.only(bottom: AppTheme.gap),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
              border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l10n.centerBilling_uploadsBlockedWarning,
                      style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                ),
              ],
            ),
          ),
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
              Text(l10n.centerBilling_balanceLabel, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              const SizedBox(height: 2),
              Text(
                formatCurrency(context, account.balance),
                style: TextStyle(
                  color: account.balance < 0 ? AppColors.danger : AppColors.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (account.amountDue > 0) ...[
                const SizedBox(height: 4),
                Text(l10n.centerBilling_amountDueLabel(formatCurrency(context, account.amountDue)),
                    style: const TextStyle(color: AppColors.amber, fontSize: 13)),
              ],
              const SizedBox(height: 12),
              const Divider(color: AppColors.border, height: 1),
              const SizedBox(height: 12),
              _row(
                l10n.centerBilling_planLabel,
                account.onPlan
                    ? l10n.centerBilling_planDaysOption(account.billingPeriodDays!)
                    : l10n.centerBilling_planNone,
              ),
              if (account.requestedBillingPeriodDays != null && account.billingPlanStatus == 'PENDING_APPROVAL')
                _row(l10n.centerBilling_planPendingLabel, l10n.centerBilling_planDaysOption(account.requestedBillingPeriodDays!)),
              if (account.billingPlanStatus == 'REJECTED' && account.billingPlanRejectionReason != null)
                _row(l10n.centerBilling_planRejectedLabel, account.billingPlanRejectionReason!),
              if (account.nextPaymentDueAt != null)
                _row(l10n.centerBilling_nextPaymentLabel, KhartoumDateFormat('MMM d, yyyy').format(account.nextPaymentDueAt!)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _requestingPlan ? null : _choosePlan,
                      child: Text(account.onPlan || account.billingPlanStatus == 'PENDING_APPROVAL'
                          ? l10n.centerBilling_changePlanButton
                          : l10n.centerBilling_choosePlanButton),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _topUp,
                      child: Text(l10n.centerBilling_topUpButton),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        Text(l10n.centerBilling_ledgerTitle,
            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: AppTheme.gap),
        if (_ledger.isEmpty)
          EmptyView(icon: Icons.receipt_long_outlined, title: l10n.centerBilling_ledgerEmpty)
        else ...[
          for (final entry in _ledger) _ledgerRow(entry, l10n),
          if (_ledgerPage < _ledgerTotalPages)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: TextButton(
                  onPressed: _loadingMoreLedger ? null : _loadMoreLedger,
                  child: _loadingMoreLedger
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.common_loadMore),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _ledgerRow(LedgerEntry entry, AppLocalizations l10n) {
    final isCredit = entry.amount >= 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(
            isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline,
            color: isCredit ? AppColors.success : AppColors.danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_ledgerTypeLabel(entry.type, l10n), style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                Text(KhartoumDateFormat('MMM d, yyyy · h:mm a').format(entry.createdAt),
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ),
          ),
          Text(
            '${isCredit ? '+' : ''}${formatCurrency(context, entry.amount)}',
            style: TextStyle(color: isCredit ? AppColors.success : AppColors.danger, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  String _ledgerTypeLabel(String type, AppLocalizations l10n) {
    switch (type) {
      case 'TOPUP':
        return l10n.centerBilling_ledgerTypeTopup;
      case 'ADJUSTMENT':
        return l10n.centerBilling_ledgerTypeAdjustment;
      case 'STUDY_CHARGE':
        return l10n.centerBilling_ledgerTypeStudyCharge;
      case 'STUDY_REFUND':
        return l10n.centerBilling_ledgerTypeStudyRefund;
      case 'SECOND_OPINION_CHARGE':
        return l10n.centerBilling_ledgerTypeSecondOpinionCharge;
      default:
        return type;
    }
  }
}
