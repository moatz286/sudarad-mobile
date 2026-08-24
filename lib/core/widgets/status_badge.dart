import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../theme/app_colors.dart';

/// Colored pill used for study/study-request statuses everywhere in the app.
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  factory StatusBadge.forStatus(String status, AppLocalizations l10n) {
    return StatusBadge(label: _label(status, l10n), color: AppColors.statusColor(status));
  }

  static String _label(String status, AppLocalizations l10n) {
    switch (status) {
      case 'PENDING':
        return l10n.common_studyStatus_pending;
      case 'CLAIMED':
        return l10n.common_studyStatus_claimed;
      case 'IN_PROGRESS':
        return l10n.common_studyStatus_inProgress;
      case 'COMPLETED':
        return l10n.common_studyStatus_completed;
      case 'REBOUND':
        return l10n.common_studyStatus_rebound;
      case 'URGENT':
        return l10n.common_studyStatus_urgent;
      case 'UPLOADED':
        return l10n.common_studyRequestStatus_uploaded;
      case 'CANCELLED':
        return l10n.common_studyRequestStatus_cancelled;
      case 'DRAFT':
        return l10n.common_reportStatus_draft;
      case 'FINAL':
        return l10n.common_reportStatus_final;
      case 'AMENDED':
        return l10n.common_reportStatus_amended;
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Colored pill for the 4 backend-supported modalities.
class ModalityBadge extends StatelessWidget {
  final String modality;

  const ModalityBadge({super.key, required this.modality});

  @override
  Widget build(BuildContext context) {
    final color = AppColors.modalityColor(modality);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        modality,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}
