import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../api/payments_api.dart';
import '../theme/app_colors.dart';
import 'payment_otp_dialog.dart';

/// Shows whether the wallet number saved on a profile has been proven by a
/// Bravo OTP, and lets the owner verify it. Bravo has no "check this wallet"
/// call, so verification is a 1 SDG charge confirmed by OTP and refunded at
/// once (see PaymentsService.initiateWalletVerification on the backend).
class WalletVerificationStatus extends StatelessWidget {
  /// What is currently typed in the field.
  final String typed;

  /// What the server holds.
  final String? saved;
  final bool verified;

  /// Called after the wallet was verified, so the caller can reload the profile.
  final VoidCallback onVerified;

  const WalletVerificationStatus({
    super.key,
    required this.typed,
    required this.saved,
    required this.verified,
    required this.onVerified,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final value = typed.trim();
    if (value.isEmpty) return const SizedBox.shrink();
    if (value != (saved ?? '')) {
      return _hint(l10n.wallet_saveFirst, AppColors.textMuted);
    }
    if (verified) {
      return _hint('✓ ${l10n.wallet_verified}', AppColors.green);
    }
    return Row(
      children: [
        Text(l10n.wallet_notVerified, style: const TextStyle(color: AppColors.amber, fontSize: 12)),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () async {
            final result = await PaymentOtpDialog.show(
              context,
              title: l10n.wallet_verifyTitle,
              amountLabel: l10n.wallet_verifyBody,
              askAccount: false,
              onInitiate: (_) => PaymentsApi().initiateWalletVerification(),
            );
            if (result != null) onVerified();
          },
          child: Text(l10n.wallet_verifyButton),
        ),
      ],
    );
  }

  Widget _hint(String text, Color color) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(text, style: TextStyle(color: color, fontSize: 12)),
      );
}
