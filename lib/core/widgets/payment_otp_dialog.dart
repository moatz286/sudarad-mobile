import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../api/payments_api.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Bravo mobile-wallet OTP debit flow: enter wallet number -> request OTP ->
/// enter OTP -> confirm. Generic across study/second-opinion/subscription
/// payments — callers only supply how to initiate and what to do on success.
/// Mirrors sudarad-frontend's PaymentOtpModal.tsx.
class PaymentOtpDialog extends StatefulWidget {
  final String title;
  final String amountLabel;
  final Future<Payment> Function(String? accountId) onInitiate;

  /// Centers pay from the wallet saved on their profile, so they are never
  /// asked for a number — pass false for them. The wallet field only appears
  /// (once) when the profile has none saved and [onSaveWallet] is given.
  final bool askAccount;
  final Future<void> Function(String accountId)? onSaveWallet;

  /// With [onSaveWallet]: proves the saved wallet is theirs by OTP (1 SDG,
  /// refunded at once) before the first real payment.
  final Future<Payment> Function()? onInitiateVerification;

  const PaymentOtpDialog({
    super.key,
    required this.title,
    required this.amountLabel,
    required this.onInitiate,
    this.askAccount = true,
    this.onSaveWallet,
    this.onInitiateVerification,
  });

  /// Shows the dialog; resolves to the completed [Payment] on success, or
  /// null if the user cancelled / closed it without completing.
  static Future<Payment?> show(
    BuildContext context, {
    required String title,
    required String amountLabel,
    required Future<Payment> Function(String? accountId) onInitiate,
    bool askAccount = true,
    Future<void> Function(String accountId)? onSaveWallet,
    Future<Payment> Function()? onInitiateVerification,
  }) {
    return showDialog<Payment>(
      context: context,
      builder: (_) => PaymentOtpDialog(
        title: title,
        amountLabel: amountLabel,
        onInitiate: onInitiate,
        askAccount: askAccount,
        onSaveWallet: onSaveWallet,
        onInitiateVerification: onInitiateVerification,
      ),
    );
  }

  @override
  State<PaymentOtpDialog> createState() => _PaymentOtpDialogState();
}

enum _PaymentStep { account, otp, success }

class _PaymentOtpDialogState extends State<PaymentOtpDialog> {
  final _accountController = TextEditingController();
  final _otpController = TextEditingController();
  final _paymentsApi = PaymentsApi();

  _PaymentStep _step = _PaymentStep.account;
  Payment? _payment;
  bool _loading = false;
  bool _needsWallet = false;
  // true while the OTP step proves wallet ownership rather than paying.
  bool _verifying = false;
  String? _error;

  bool get _showAccountField => _step == _PaymentStep.account && (widget.askAccount || _needsWallet);

  @override
  void initState() {
    super.initState();
    if (!widget.askAccount) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startPayment(null));
    }
  }

  @override
  void dispose() {
    _accountController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _startPayment(String? accountId) async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final payment = await widget.onInitiate(accountId);
      if (!mounted) return;
      setState(() {
        _payment = payment;
        _needsWallet = false;
        _step = _PaymentStep.otp;
      });
    } catch (e) {
      if (!mounted) return;
      final message = paymentErrorMessage(e, l10n.paymentOtp_startFailed);
      if (!widget.askAccount && widget.onSaveWallet != null && message.toLowerCase().contains('wallet number')) {
        setState(() => _needsWallet = true);
      } else {
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _requestOtp() async {
    final l10n = AppLocalizations.of(context)!;
    final accountId = _accountController.text.trim();
    if (!RegExp(r'^\d{9,15}$').hasMatch(accountId)) {
      setState(() => _error = l10n.paymentOtp_invalidWalletNumber);
      return;
    }
    if (!widget.askAccount && widget.onSaveWallet != null) {
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        await widget.onSaveWallet!(accountId);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = paymentErrorMessage(e, l10n.paymentOtp_startFailed);
        });
        return;
      }
      if (widget.onInitiateVerification != null) {
        await _startVerification();
      } else {
        await _startPayment(null);
      }
      return;
    }
    await _startPayment(accountId);
  }

  Future<void> _startVerification() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final payment = await widget.onInitiateVerification!();
      if (!mounted) return;
      setState(() {
        _payment = payment;
        _verifying = true;
        _needsWallet = false;
        _step = _PaymentStep.otp;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = paymentErrorMessage(e, l10n.paymentOtp_startFailed));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    final l10n = AppLocalizations.of(context)!;
    final payment = _payment;
    final otp = _otpController.text.trim();
    if (payment == null || !RegExp(r'^\d{4,8}$').hasMatch(otp)) {
      setState(() => _error = l10n.paymentOtp_invalidOtp);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final confirmed = await _paymentsApi.confirmPayment(payment.id, otp);
      if (!mounted) return;
      if (confirmed.isCompleted && _verifying) {
        // Wallet proven — now start the real payment (a second code).
        setState(() {
          _verifying = false;
          _payment = null;
          _otpController.clear();
          _step = _PaymentStep.account;
        });
        await _startPayment(null);
        return;
      }
      if (confirmed.isCompleted) {
        setState(() {
          _payment = confirmed;
          _step = _PaymentStep.success;
        });
      } else {
        setState(() {
          _payment = confirmed;
          _error = confirmed.lastResponseMessage ?? l10n.paymentOtp_couldNotConfirmFallback;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = paymentErrorMessage(e, l10n.paymentOtp_confirmFailed));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.smartphone, color: AppColors.primary, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text(widget.title)),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.amountLabel, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: AppTheme.gap),
            if (_step == _PaymentStep.account && !_showAccountField) ...[
              const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator())),
            ] else if (_showAccountField) ...[
              TextField(
                controller: _accountController,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.paymentOtp_walletPhoneLabel,
                  hintText: 'e.g. 0115979161',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.paymentOtp_receiveCodeNotice,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ] else if (_step == _PaymentStep.otp) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.green.withValues(alpha: 0.1),
                  border: Border.all(color: AppColors.green.withValues(alpha: 0.4)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_user, size: 16, color: AppColors.green),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.paymentOtp_codeSentTo(_payment?.maskedAccountId ?? l10n.paymentOtp_yourWalletFallback),
                        style: const TextStyle(color: AppColors.green, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              if (_verifying) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.wallet_verifyNote,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
              ],
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.paymentOtp_otpLabel, hintText: '12345'),
              ),
              if (_payment != null && _payment!.attemptsRemaining < 5) ...[
                const SizedBox(height: 4),
                Text(
                  l10n.paymentOtp_attemptsRemaining(_payment!.attemptsRemaining),
                  style: const TextStyle(color: AppColors.amber, fontSize: 11),
                ),
              ],
            ] else ...[
              const SizedBox(height: 8),
              const Icon(Icons.check_circle, color: AppColors.green, size: 44),
              const SizedBox(height: 8),
              Text(l10n.paymentOtp_paymentSuccessful, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (_payment?.transactionId != null) ...[
                const SizedBox(height: 4),
                Text(l10n.paymentOtp_refPrefix(_payment!.transactionId!),
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ],
            if (_error != null && _step != _PaymentStep.success) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 14, color: AppColors.danger),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: _step == _PaymentStep.success
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_payment),
                child: Text(l10n.paymentOtp_done),
              ),
            ]
          : [
              TextButton(
                onPressed: _loading ? null : () => Navigator.of(context).pop(null),
                child: Text(l10n.common_cancel),
              ),
              FilledButton(
                onPressed: _loading || (_step == _PaymentStep.account && !_showAccountField)
                    ? null
                    : (_step == _PaymentStep.account ? _requestOtp : _confirm),
                child: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_step == _PaymentStep.account ? l10n.paymentOtp_sendCode : l10n.paymentOtp_confirmPayment),
              ),
            ],
    );
  }
}
