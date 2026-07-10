import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/study.dart';
import '../models/study_request.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'status_badge.dart';

final _dateFormat = DateFormat('MMM d, h:mm a');

class StudyCard extends StatelessWidget {
  final Study study;
  final VoidCallback? onTap;

  const StudyCard({super.key, required this.study, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ModalityBadge(modality: study.modality.toJson()),
                  const SizedBox(width: 8),
                  if (study.isUrgent) const StatusBadge(label: 'Urgent', color: AppColors.danger),
                  const Spacer(),
                  StatusBadge.forStatus(study.status.toJson()),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                study.patientName.isNotEmpty ? study.patientName : 'Unknown patient',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'ID: ${study.patientId.isNotEmpty ? study.patientId : '—'}',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.schedule_rounded,
                      size: 14,
                      color: study.isOverdue ? AppColors.danger : AppColors.textMuted),
                  const SizedBox(width: 4),
                  Text(
                    study.deadline != null
                        ? _dateFormat.format(study.deadline!)
                        : 'No deadline',
                    style: TextStyle(
                      color: study.isOverdue ? AppColors.danger : AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'SDG ${study.price}',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudyRequestCard extends StatelessWidget {
  final StudyRequest request;
  final VoidCallback? onTap;

  const StudyRequestCard({super.key, required this.request, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ModalityBadge(modality: request.modality.toJson()),
                  const Spacer(),
                  StatusBadge.forStatus(request.status.toJson()),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                request.patientName,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              if (request.accessionCode != null) ...[
                const SizedBox(height: 4),
                Text(
                  request.accessionCode!,
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 12,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                _dateFormat.format(request.createdAt),
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
