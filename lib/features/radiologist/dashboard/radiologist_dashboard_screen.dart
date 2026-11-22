import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/room_entry_tile.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Combined data the radiologist dashboard needs in one fetch: profile,
/// currently-assigned studies, and performance stats.
class RadiologistDashboardData {
  final RadiologistProfile profile;
  final List<Study> myStudies;
  final Map<String, dynamic> performance;

  RadiologistDashboardData({required this.profile, required this.myStudies, required this.performance});
}

/// Fetches [RadiologistDashboardData] for [RadiologistDashboardScreen].
final radiologistDashboardProvider = FutureProvider.autoDispose<RadiologistDashboardData>((ref) async {
  final api = RadiologistApi();
  final studiesApi = StudiesApi();
  final results = await Future.wait([
    api.myProfile(),
    studiesApi.myStudies(),
    api.performance(),
  ]);
  return RadiologistDashboardData(
    profile: results[0] as RadiologistProfile,
    myStudies: results[1] as List<Study>,
    performance: results[2] as Map<String, dynamic>,
  );
});

/// Radiologist home: profile summary, capacity/slots, performance stats,
/// and a preview of currently-assigned studies.
class RadiologistDashboardScreen extends ConsumerWidget {
  const RadiologistDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final asyncData = ref.watch(radiologistDashboardProvider);

    return RefreshIndicator(
      onRefresh: () => withCacheBypass(() => ref.refresh(radiologistDashboardProvider.future)),
      child: asyncData.when(
        loading: () => const LoadingShimmerList(),
        error: (err, _) => ListView(
          children: [
            const SizedBox(height: 80),
            ErrorView(
              message: friendlyErrorMessage(err, fallback: l10n.radDashboard_loadFailed),
              onRetry: () => ref.invalidate(radiologistDashboardProvider),
            ),
          ],
        ),
        data: (data) {
          final inProgress = data.myStudies.where((s) => s.status == StudyStatus.inProgress || s.status == StudyStatus.claimed).toList();
          final completed = data.myStudies.where((s) => s.status == StudyStatus.completed).length;

          final completionRate = (data.performance['completionRate'] as num?)?.toDouble() ?? 0;
          final totalEarnings = (data.performance['totalEarnings'] as num?)?.toDouble() ?? 0;
          final currentTier = data.performance['currentTier'] as String?;

          return ListView(
            padding: const EdgeInsets.all(AppTheme.spacing),
            children: [
              if (!data.profile.isVerified) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.12),
                    border: Border.all(color: AppColors.amber.withValues(alpha: 0.4)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_top_rounded, size: 16, color: AppColors.amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l10n.radDashboard_verificationPending,
                            style: const TextStyle(color: AppColors.amber, fontSize: 13)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTheme.gap),
              ],
              if (data.profile.contractedCenterId != null) ...[
                RoomEntryTile(
                  centerName: data.profile.contractedCenterName ?? '',
                  onTap: () => context.push('/radiologist/room', extra: {
                    'centerId': data.profile.contractedCenterId!,
                    'centerName': data.profile.contractedCenterName ?? '',
                  }),
                ),
                const SizedBox(height: AppTheme.gap),
              ],
              InkWell(
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                onTap: () => context.push('/radiologist/slots'),
                child: Container(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.star_rounded, color: AppColors.amber, size: 18),
                                const SizedBox(width: 4),
                                Text(data.profile.rating.toStringAsFixed(1),
                                    style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold)),
                                Text(' (${data.profile.totalReviews})',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(l10n.radDashboard_tierPrefix(data.profile.tier), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${inProgress.length}/${data.profile.slots}',
                              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(l10n.radDashboard_activeSlots, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                        ],
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.gap),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppTheme.gap,
                crossAxisSpacing: AppTheme.gap,
                childAspectRatio: 1.8,
                children: [
                  _statTile(l10n.radDashboard_statCompleted, '$completed', AppColors.success, Icons.check_circle_rounded),
                  _statTile(l10n.radDashboard_statInProgress, '${inProgress.length}', AppColors.primary, Icons.pending_actions_rounded),
                ],
              ),
              const SizedBox(height: AppTheme.gap),
              Container(
                padding: const EdgeInsets.all(AppTheme.spacing),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(l10n.radDashboard_completionRate,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        const Spacer(),
                        Text('${completionRate.toStringAsFixed(0)}%',
                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (completionRate / 100).clamp(0, 1),
                        backgroundColor: AppColors.surfaceAlt,
                        color: AppColors.primary,
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: AppTheme.gap),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(formatCurrency(context, totalEarnings),
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 15)),
                              Text(l10n.radDashboard_totalEarnings,
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                            ],
                          ),
                        ),
                        if (currentTier != null)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(currentTier,
                                  style: const TextStyle(
                                      color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 15)),
                              Text(l10n.radDashboard_tierLabel, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => context.go('/radiologist/available'),
                      icon: const Icon(Icons.search_rounded),
                      label: Text(l10n.radDashboard_availableStudiesButton),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/radiologist/my-studies'),
                      icon: const Icon(Icons.assignment_rounded),
                      label: Text(l10n.radDashboard_myStudiesButton),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.gap),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/radiologist/earnings'),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(l10n.radDashboard_earningsButton),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/profile'),
                      icon: const Icon(Icons.badge_outlined),
                      label: Text(l10n.radDashboard_myProfileButton),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.gap),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/radiologist/reports'),
                  icon: const Icon(Icons.description_outlined),
                  label: Text(l10n.radDashboard_reportsButton),
                ),
              ),
              const SizedBox(height: AppTheme.gap),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/radiologist/second-opinions'),
                      icon: const Icon(Icons.forum_outlined),
                      label: Text(l10n.radDashboard_secondOpinionsButton),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/radiologist/collaboration'),
                      icon: const Icon(Icons.groups_outlined),
                      label: Text(l10n.radDashboard_consultationsButton),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.gap),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/radiologist/doctor-consult'),
                  icon: const Icon(Icons.medical_information_outlined),
                  label: Text(l10n.radDashboard_doctorConsultsButton),
                ),
              ),
              const SizedBox(height: AppTheme.gap),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/radiologist/teaching-panel'),
                  icon: const Icon(Icons.groups_2_outlined),
                  label: Text(l10n.radDashboard_teachingPanelButton),
                ),
              ),
              const SizedBox(height: 24),
              Text(l10n.radDashboard_statInProgress, style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (inProgress.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(l10n.radDashboard_noStudiesInProgress, style: const TextStyle(color: AppColors.textSecondary)),
                )
              else
                ...inProgress.take(5).map((s) => Padding(
                      padding: const EdgeInsets.only(bottom: AppTheme.gap),
                      child: StudyCard(study: s, onTap: () => context.push('/radiologist/studies/${s.id}')),
                    )),
            ],
          );
        },
      ),
    );
  }

  Widget _statTile(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 16)),
              Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
