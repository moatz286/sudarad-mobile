import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study_request.dart';
import '../../../core/providers/upload_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';

final _pendingRequestsProvider = FutureProvider.autoDispose<List<StudyRequest>>((ref) async {
  return StudyRequestsApi().list(status: StudyRequestStatus.pending);
});

class TechnicianDashboardScreen extends ConsumerWidget {
  const TechnicianDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncRequests = ref.watch(_pendingRequestsProvider);
    final uploads = ref.watch(uploadQueueProvider);
    final activeUploads = uploads.where((u) => u.status.name != 'completed').length;

    return RefreshIndicator(
      onRefresh: () => ref.refresh(_pendingRequestsProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          const Text('Ingestion methods',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          _MethodCard(
            icon: Icons.cable_rounded,
            title: 'USB-C Ethernet',
            subtitle: 'Direct from scanner console',
            color: AppColors.primary,
            highlighted: true,
            onTap: () => context.go('/technician/direct-receive'),
          ),
          const SizedBox(height: AppTheme.gap),
          _MethodCard(
            icon: Icons.router_rounded,
            title: 'Agent Discovery',
            subtitle: 'Via PC or Raspberry Pi bridge',
            color: AppColors.cyan,
            onTap: () => context.go('/technician/agent-discovery'),
          ),
          const SizedBox(height: AppTheme.gap),
          _MethodCard(
            icon: Icons.usb_rounded,
            title: 'USB Import',
            subtitle: 'From a USB OTG drive',
            color: AppColors.purple,
            onTap: () => context.go('/technician/usb-import'),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Text('Upload queue',
                  style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              const Spacer(),
              if (activeUploads > 0)
                StatusBadgeText(text: '$activeUploads active'),
            ],
          ),
          const SizedBox(height: 24),
          const Text('Waiting for scan',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          asyncRequests.when(
            loading: () => const LoadingShimmerList(itemCount: 3, itemHeight: 80),
            error: (err, __) => ErrorView(
              message: friendlyErrorMessage(err, fallback: 'Failed to load pending requests'),
              onRetry: () => ref.invalidate(_pendingRequestsProvider),
            ),
            data: (requests) => requests.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No pending requests', style: TextStyle(color: AppColors.textSecondary)),
                  )
                : Column(
                    children: requests
                        .take(5)
                        .map((r) => Padding(
                              padding: const EdgeInsets.only(bottom: AppTheme.gap),
                              child: StudyRequestCard(request: r),
                            ))
                        .toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class StatusBadgeText extends StatelessWidget {
  final String text;
  const StatusBadgeText({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class _MethodCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool highlighted;
  final VoidCallback onTap;

  const _MethodCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: highlighted ? color.withValues(alpha: 0.6) : AppColors.border, width: highlighted ? 1.5 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
