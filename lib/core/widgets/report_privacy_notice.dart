import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../theme/app_colors.dart';

/// Reminder shown wherever a radiologist writes report text: cases are shown
/// by reference number only, and report text can later be read by others, so
/// it must not contain patient identifiers.
class ReportPrivacyNotice extends StatelessWidget {
  const ReportPrivacyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.12),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.privacy_tip_outlined, size: 16, color: AppColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.reportPrivacy_notice,
              style: const TextStyle(color: AppColors.amber, fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
