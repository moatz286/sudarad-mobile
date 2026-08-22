import 'package:flutter/material.dart';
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
  final Future<Payment> Function(String accountId) onInitiate;

  const PaymentOtpDialog({
    super.key,
    required this.title,
    required this.amountLabel,
    required this.onInitiate,
  });

  /// Shows the dialog; resolves to the completed [Payment] on success, or
  /// null if the user cancelled / closed it without completing.
  static Future<Payment?> show(
    BuildContext context, {
    required String title,
    required String amountLabel,
    required Future<Payment> Function(String accountId) onInitiate,
  }) {
    return showDialog<Payment>(
      context: context,
      builder: (_) => PaymentOtpDialog(
        title: title,
        amountLabel: amountLabel,
        onInitiate: onInitiate,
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
  String? _error;

  @override
  void dispose() {
    _accountController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    final accountId = _accountController.text.trim();
    if (!RegExp(r'^\d{9,15}$').hasMatch(accountId)) {
      setState(() => _error = 'Enter a valid wallet/phone number (9-15 digits).');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final payment = await widget.onInitiate(accountId);
      if (!mounted) return;
      setState(() {
        _payment = payment;
        _step = _PaymentStep.otp;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = paymentErrorMessage(e, 'Could not start the payment. Please try again.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    final payment = _payment;
    final otp = _otpController.text.trim();
    if (payment == null || !RegExp(r'^\d{4,8}$').hasMatch(otp)) {
      setState(() => _error = 'Enter the OTP you received.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final confirmed = await _paymentsApi.confirmPayment(payment.id, otp);
      if (!mounted) return;
      if (confirmed.isCompleted) {
        setState(() {
          _payment = confirmed;
          _step = _PaymentStep.success;
        });
      } else {
        setState(() {
          _payment = confirmed;
          _error = confirmed.lastResponseMessage ?? 'Payment could not be confirmed.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = paymentErrorMessage(e, 'Could not confirm the payment. Please try again.'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            if (_step == _PaymentStep.account) ...[
              TextField(
                controller: _accountController,
                keyboardType: TextInputType.phone,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Wallet / phone number',
                  hintText: 'e.g. 0115979161',
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                "You'll receive a one-time code on this wallet to authorize the payment.",
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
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
                        'Code sent to ${_payment?.maskedAccountId ?? 'your wallet'}',
                        style: const TextStyle(color: AppColors.green, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.gap),
              TextField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'One-time code', hintText: '12345'),
              ),
              if (_payment != null && _payment!.attemptsRemaining < 5) ...[
                const SizedBox(height: 4),
                Text(
                  '${_payment!.attemptsRemaining} attempt(s) remaining.',
                  style: const TextStyle(color: AppColors.amber, fontSize: 11),
                ),
              ],
            ] else ...[
              const SizedBox(height: 8),
              const Icon(Icons.check_circle, color: AppColors.green, size: 44),
              const SizedBox(height: 8),
              const Text('Payment successful', style: TextStyle(fontWeight: FontWeight.w600)),
              if (_payment?.transactionId != null) ...[
                const SizedBox(height: 4),
                Text('Ref: ${_payment!.transactionId}',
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
                child: const Text('Done'),
              ),
            ]
          : [
              TextButton(
                onPressed: _loading ? null : () => Navigator.of(context).pop(null),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: _loading ? null : (_step == _PaymentStep.account ? _requestOtp : _confirm),
                child: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(_step == _PaymentStep.account ? 'Send code' : 'Confirm payment'),
              ),
            ],
    );
  }
}
