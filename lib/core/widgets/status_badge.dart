import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Colored pill used for study/study-request statuses everywhere in the app.
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  factory StatusBadge.forStatus(String status) {
    return StatusBadge(label: _label(status), color: AppColors.statusColor(status));
  }

  static String _label(String status) {
    switch (status) {
      case 'PENDING':
        return 'Pending';
      case 'CLAIMED':
        return 'Claimed';
      case 'IN_PROGRESS':
        return 'In Progress';
      case 'COMPLETED':
        return 'Completed';
      case 'REBOUND':
        return 'Rebound';
      case 'URGENT':
        return 'Urgent';
      case 'UPLOADED':
        return 'Uploaded';
      case 'CANCELLED':
        return 'Cancelled';
      case 'DRAFT':
        return 'Draft';
      case 'FINAL':
        return 'Final';
      case 'AMENDED':
        return 'Amended';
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
