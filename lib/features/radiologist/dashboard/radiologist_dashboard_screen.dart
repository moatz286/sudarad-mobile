import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/models/study.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';

class RadiologistDashboardData {
  final RadiologistProfile profile;
  final List<Study> myStudies;
  final Map<String, dynamic> performance;

  RadiologistDashboardData({required this.profile, required this.myStudies, required this.performance});
}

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

class RadiologistDashboardScreen extends ConsumerWidget {
  const RadiologistDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(radiologistDashboardProvider);

    return RefreshIndicator(
      onRefresh: () => ref.refresh(radiologistDashboardProvider.future),
      child: asyncData.when(
        loading: () => const LoadingShimmerList(),
        error: (_, __) => ListView(
          children: [
            const SizedBox(height: 80),
            ErrorView(message: 'Failed to load dashboard', onRetry: () => ref.invalidate(radiologistDashboardProvider)),
          ],
        ),
        data: (data) {
          final inProgress = data.myStudies.where((s) => s.status == StudyStatus.inProgress || s.status == StudyStatus.claimed).toList();
          final completed = data.myStudies.where((s) => s.status == StudyStatus.completed).length;

          return ListView(
            padding: const EdgeInsets.all(AppTheme.spacing),
            children: [
              Container(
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
                          Text('Tier: ${data.profile.tier}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${inProgress.length}/${data.profile.slots}',
                            style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 16)),
                        const Text('active slots', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                      ],
                    ),
                  ],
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
                  _statTile('Completed', '$completed', AppColors.success, Icons.check_circle_rounded),
                  _statTile('In progress', '${inProgress.length}', AppColors.primary, Icons.pending_actions_rounded),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => context.go('/radiologist/available'),
                      icon: const Icon(Icons.search_rounded),
                      label: const Text('Available Studies'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/radiologist/my-studies'),
                      icon: const Icon(Icons.assignment_rounded),
                      label: const Text('My Studies'),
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
                      label: const Text('Earnings'),
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push('/radiologist/profile'),
                      icon: const Icon(Icons.badge_outlined),
                      label: const Text('My Profile'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Text('In progress', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (inProgress.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No studies in progress', style: TextStyle(color: AppColors.textSecondary)),
                )
              else
                ...inProgress.take(5).map((s) => Padding(
                      padding: const EdgeInsets.only(bottom: AppTheme.gap),
                      child: StudyCard(study: s, onTap: () => context.push('/radiologist/viewer/${s.id}')),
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
