import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/generated/app_localizations.dart';
import '../models/upload_item.dart';
import '../providers/upload_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Persistent upload progress tray, meant to be placed at the bottom of
/// every role shell (above the bottom nav bar). Collapses to nothing when
/// the queue is empty.
class UploadTray extends ConsumerWidget {
  const UploadTray({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(uploadQueueProvider);
    final active = items
        .where((e) => e.status != UploadStatus.completed)
        .toList();

    if (active.isEmpty) return const SizedBox.shrink();

    final inProgress = active.where((e) =>
        e.status == UploadStatus.uploading ||
        e.status == UploadStatus.ingesting ||
        e.status == UploadStatus.linking);
    final failed = active.where((e) => e.status == UploadStatus.failed).length;
    final l10n = AppLocalizations.of(context)!;

    return GestureDetector(
      onTap: () => _showTraySheet(context),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: AppTheme.spacing, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: failed > 0 ? AppColors.danger : AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                failed > 0
                    ? l10n.uploadTray_failedBanner(failed)
                    : l10n.uploadTray_inProgressBanner(inProgress.length),
                style: TextStyle(
                  color: failed > 0 ? AppColors.danger : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(Icons.keyboard_arrow_up_rounded, color: AppColors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  void _showTraySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _UploadTraySheet(),
    );
  }
}

class _UploadTraySheet extends ConsumerWidget {
  const _UploadTraySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(uploadQueueProvider);
    final l10n = AppLocalizations.of(context)!;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppTheme.spacing),
              child: Row(
                children: [
                  Text(l10n.uploadTray_title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      )),
                ],
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(l10n.uploadTray_empty, style: const TextStyle(color: AppColors.textSecondary)),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
                      itemBuilder: (context, index) => _UploadItemTile(item: items[index]),
                    ),
            ),
            const SizedBox(height: AppTheme.spacing),
          ],
        );
      },
    );
  }
}

class _UploadItemTile extends ConsumerWidget {
  final UploadItem item;

  const _UploadItemTile({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(uploadQueueProvider.notifier);
    final l10n = AppLocalizations.of(context)!;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.patientName,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _statusChip(l10n, item.status),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: item.progress.clamp(0, 1),
              minHeight: 6,
              backgroundColor: AppColors.border,
              color: item.status == UploadStatus.failed ? AppColors.danger : AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                l10n.uploadTray_filesProgress(item.currentFileIndex, item.totalFiles),
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              const Spacer(),
              if (item.status == UploadStatus.failed)
                TextButton(
                  onPressed: () => notifier.retry(item.id),
                  child: Text(l10n.common_retry),
                ),
              if (item.status == UploadStatus.queued || item.status == UploadStatus.paused)
                TextButton(
                  onPressed: () => notifier.pause(item.id),
                  child: Text(l10n.uploadTray_pause),
                ),
              if (item.status == UploadStatus.paused)
                TextButton(
                  onPressed: () => notifier.resume(item.id),
                  child: Text(l10n.uploadTray_resume),
                ),
              IconButton(
                onPressed: () => notifier.remove(item.id),
                icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
              ),
            ],
          ),
          if (item.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                item.error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 11),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusChip(AppLocalizations l10n, UploadStatus status) {
    final (label, color) = switch (status) {
      UploadStatus.queued => (l10n.uploadTray_statusQueued, AppColors.textSecondary),
      UploadStatus.ingesting => (l10n.uploadTray_statusIngesting, AppColors.primary),
      UploadStatus.uploading => (l10n.uploadTray_statusUploading, AppColors.primary),
      UploadStatus.paused => (l10n.uploadTray_statusPaused, AppColors.amber),
      UploadStatus.failed => (l10n.uploadTray_statusFailed, AppColors.danger),
      UploadStatus.linking => (l10n.uploadTray_statusLinking, AppColors.cyan),
      UploadStatus.completed => (l10n.uploadTray_statusDone, AppColors.success),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
