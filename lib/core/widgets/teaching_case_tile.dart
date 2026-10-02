import 'package:flutter/material.dart';
import '../api/teaching_library_api.dart';
import '../theme/app_colors.dart';
import 'status_badge.dart';
import '../../l10n/generated/app_localizations.dart';
import '../utils/khartoum_time.dart';

/// The shared summary content (badges, description, attribution, notes) for
/// a [TeachingFavorite] card — used by both the Cases tab (public feed) and
/// the Bookmarks screen (the caller's own saved cases), which differ only in
/// which action buttons surround it.
class TeachingCaseTile extends StatelessWidget {
  final TeachingFavorite favorite;

  const TeachingCaseTile({super.key, required this.favorite});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final sharedBy = favorite.sharedByName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (favorite.modality != null) ModalityBadge(modality: favorite.modality!),
            if (favorite.isUrgent) StatusBadge(label: l10n.common_urgent, color: AppColors.danger),
            if (favorite.isTumorCase) StatusBadge(label: l10n.common_tumor, color: AppColors.amber),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          (favorite.description != null && favorite.description!.isNotEmpty)
              ? favorite.description!
              : l10n.teachingLibrary_untitledCase,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
        ),
        if (favorite.centerName != null) ...[
          const SizedBox(height: 4),
          Text(favorite.centerName!, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ],
        const SizedBox(height: 4),
        Row(
          children: [
            if (sharedBy != null) ...[
              Expanded(
                child: Text(
                  l10n.teachingLibrary_sharedBy(sharedBy),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
              ),
            ],
            if (favorite.createdAt != null)
              Text(KhartoumDateFormat.yMMMd().format(favorite.createdAt!),
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
          ],
        ),
        if (favorite.notes != null && favorite.notes!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(favorite.notes!, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ],
    );
  }
}
