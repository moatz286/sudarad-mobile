import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/upload_item.dart';
import '../../../core/providers/upload_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Technician-only: full-screen list of every item in [uploadQueueProvider]
/// with per-item progress/status, reachable from the technician shell's
/// upload icon (a summary of the same queue also floats as [UploadTray] on
/// other screens).
class UploadProgressScreen extends ConsumerWidget {
  const UploadProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final items = ref.watch(uploadQueueProvider);
    final notifier = ref.read(uploadQueueProvider.notifier);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.uploadProgress_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: items.isEmpty
          ? EmptyView(icon: Icons.cloud_upload_outlined, title: l10n.uploadProgress_noUploadsYet)
          : ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) {
                final item = items[index];
                return Container(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.patientName,
                          style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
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
                          Text(l10n.uploadProgress_progressLabel(item.status.name, item.currentFileIndex, item.totalFiles),
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          const Spacer(),
                          if (item.status == UploadStatus.failed)
                            TextButton(onPressed: () => notifier.retry(item.id), child: Text(l10n.uploadProgress_retry)),
                          if (item.status == UploadStatus.queued)
                            TextButton(onPressed: () => notifier.pause(item.id), child: Text(l10n.uploadProgress_pause)),
                          if (item.status == UploadStatus.paused)
                            TextButton(onPressed: () => notifier.resume(item.id), child: Text(l10n.uploadProgress_resume)),
                        ],
                      ),
                    ],
                  ),
                );
              },
            )),
    );
  }
}
