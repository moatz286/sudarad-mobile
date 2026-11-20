import 'package:flutter/material.dart';
import '../../l10n/generated/app_localizations.dart';
import '../models/study.dart';
import '../models/study_request.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'status_badge.dart';
import '../utils/khartoum_time.dart';

final _dateFormat = KhartoumDateFormat('MMM d, h:mm a');

/// Summary card for a [Study] — modality/urgency/status badges, patient
/// name/id, deadline, and price — used across study list screens
/// (available studies, my studies, center studies).
class StudyCard extends StatelessWidget {
  final Study study;
  final VoidCallback? onTap;

  const StudyCard({super.key, required this.study, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
                  ModalityBadge(modality: study.modalityCode),
                  const SizedBox(width: 8),
                  if (study.isUrgent) StatusBadge(label: l10n.common_urgent, color: AppColors.danger),
                  const Spacer(),
                  StatusBadge.forStatus(study.status.toJson(), l10n),
                ],
              ),
              if (study.shiftStage != null && study.shiftDeadlineAt != null) ...[
                const SizedBox(height: 8),
                Text(
                  study.shiftStage == 'OWNER'
                      ? l10n.common_shiftReserved(_dateFormat.format(study.shiftDeadlineAt!))
                      : l10n.common_shiftRoomOnly(_dateFormat.format(study.shiftDeadlineAt!)),
                  style: const TextStyle(color: AppColors.warning, fontSize: 12),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                study.patientName.isNotEmpty ? study.patientName : l10n.common_unknownPatient,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.common_idPrefix(study.patientId.isNotEmpty ? study.patientId : '—'),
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
                        : l10n.common_noDeadline,
                    style: TextStyle(
                      color: study.isOverdue ? AppColors.danger : AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formatCurrency(context, study.price),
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

/// Summary card for a [StudyRequest] — modality/status badges, patient
/// name, accession code, and creation date — used on the center's study
/// request list.
class StudyRequestCard extends StatelessWidget {
  final StudyRequest request;
  final VoidCallback? onTap;

  const StudyRequestCard({super.key, required this.request, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
                  StatusBadge.forStatus(request.status.toJson(), l10n),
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
