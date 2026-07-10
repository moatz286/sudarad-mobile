import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/study_card.dart';

class CenterDashboardData {
  final List<Study> studies;
  final List<StudyRequest> requests;

  CenterDashboardData({required this.studies, required this.requests});
}

final centerDashboardProvider =
    FutureProvider.autoDispose.family<CenterDashboardData, String>((ref, centerId) async {
  final studiesApi = StudiesApi();
  final requestsApi = StudyRequestsApi();
  final results = await Future.wait([
    studiesApi.centerStudies(centerId),
    requestsApi.list(),
  ]);
  return CenterDashboardData(
    studies: results[0] as List<Study>,
    requests: results[1] as List<StudyRequest>,
  );
});

class CenterDashboardScreen extends ConsumerWidget {
  const CenterDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final centerId = ref.watch(authProvider).user?.medicalCenterId;

    if (centerId == null) {
      return const Center(
        child: Text('No medical center linked to this account.',
            style: TextStyle(color: AppColors.textSecondary)),
      );
    }

    final asyncData = ref.watch(centerDashboardProvider(centerId));

    return RefreshIndicator(
      onRefresh: () => ref.refresh(centerDashboardProvider(centerId).future),
      child: asyncData.when(
        loading: () => const LoadingShimmerList(),
        error: (err, _) => ListView(
          children: [
            const SizedBox(height: 80),
            ErrorView(
              message: 'Could not load dashboard data.',
              onRetry: () => ref.invalidate(centerDashboardProvider(centerId)),
            ),
          ],
        ),
        data: (data) => _DashboardBody(data: data),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  final CenterDashboardData data;

  const _DashboardBody({required this.data});

  @override
  Widget build(BuildContext context) {
    final pending = data.requests.where((r) => r.status == StudyRequestStatus.pending).length;
    final completed = data.studies.where((s) => s.status == StudyStatus.completed).length;
    final totalSpent = data.studies.fold<num>(0, (sum, s) => sum + s.price);

    final recentStudies = [...data.studies]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppTheme.gap,
          crossAxisSpacing: AppTheme.gap,
          childAspectRatio: 1.6,
          children: [
            _StatCard(label: 'Total Studies', value: '${data.studies.length}', color: AppColors.primary, icon: Icons.folder_copy_rounded),
            _StatCard(label: 'Pending Requests', value: '$pending', color: AppColors.amber, icon: Icons.hourglass_empty_rounded),
            _StatCard(label: 'Completed', value: '$completed', color: AppColors.success, icon: Icons.check_circle_rounded),
            _StatCard(label: 'Total Spent', value: 'SDG $totalSpent', color: AppColors.cyan, icon: Icons.payments_rounded),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => context.push('/center/study-requests/new'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Study Request'),
              ),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/center/studies'),
                icon: const Icon(Icons.list_alt_rounded),
                label: const Text('All Studies'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Text('Recent studies',
            style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (recentStudies.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('No studies yet', style: TextStyle(color: AppColors.textSecondary)),
            ),
          )
        else
          ...recentStudies.take(5).map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.gap),
                  child: StudyCard(study: s, onTap: () => context.push('/center/studies/${s.id}')),
                ),
              ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _StatCard({required this.label, required this.value, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const Spacer(),
          Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}
