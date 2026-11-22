import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/slots_api.dart';
import '../../../core/api/studies_api.dart';
import '../../../core/api/study_requests_api.dart';
import '../../../core/models/study.dart';
import '../../../core/models/study_request.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/room_entry_tile.dart';
import '../../../core/widgets/study_card.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Combined data for [CenterDashboardScreen]'s single fetch: the center's
/// profile, its studies, and its study requests.
class CenterDashboardData {
  final List<Study> studies;
  final List<StudyRequest> requests;
  final MedicalCenter? center;

  CenterDashboardData({required this.studies, required this.requests, this.center});
}

/// Fetches [CenterDashboardData] for [CenterDashboardScreen].
final centerDashboardProvider = FutureProvider.autoDispose<CenterDashboardData>((ref) async {
  final studiesApi = StudiesApi();
  final requestsApi = StudyRequestsApi();
  final centersApi = CentersApi();
  // The center id isn't reliably present on the decoded auth profile (the
  // backend's /auth/me and /auth/login responses don't include the
  // medicalCenter relation), so resolve it server-side via /centers/my-center
  // the same way settings/pricing already do, instead of trusting the JWT profile.
  final center = await centersApi.myCenter();
  final results = await Future.wait([
    studiesApi.centerStudies(center.id),
    requestsApi.list(),
  ]);
  return CenterDashboardData(
    studies: results[0] as List<Study>,
    requests: results[1] as List<StudyRequest>,
    center: center,
  );
});

/// Center-admin home: overview of the center's studies and pending study
/// requests.
class CenterDashboardScreen extends ConsumerWidget {
  const CenterDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(centerDashboardProvider);
    final l10n = AppLocalizations.of(context)!;

    return RefreshIndicator(
      onRefresh: () => withCacheBypass(() => ref.refresh(centerDashboardProvider.future)),
      child: asyncData.when(
        loading: () => const LoadingShimmerList(),
        error: (err, _) => ListView(
          children: [
            const SizedBox(height: 80),
            ErrorView(
              message: friendlyErrorMessage(err, fallback: l10n.centerDashboard_loadError),
              onRetry: () => ref.invalidate(centerDashboardProvider),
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
    final l10n = AppLocalizations.of(context)!;
    final pending = data.requests.where((r) => r.status == StudyRequestStatus.pending).length;
    final completed = data.studies.where((s) => s.status == StudyStatus.completed).length;
    final totalSpent = data.studies.fold<num>(0, (sum, s) => sum + s.price);

    final recentStudies = [...data.studies]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        if (data.center != null && !data.center!.isVerified) ...[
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
                  child: Text(l10n.centerDashboard_pendingVerification,
                      style: const TextStyle(color: AppColors.amber, fontSize: 13)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.gap),
        ],
        if (data.center != null && data.center!.isVerified) ...[
          RoomEntryTile(
            centerName: data.center!.name,
            onTap: () => context.push(
              '/center/room',
              extra: {'centerId': data.center!.id, 'centerName': data.center!.name},
            ),
          ),
          const SizedBox(height: AppTheme.gap),
        ],
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppTheme.gap,
          crossAxisSpacing: AppTheme.gap,
          childAspectRatio: 1.6,
          children: [
            _StatCard(label: l10n.centerDashboard_totalStudies, value: '${data.studies.length}', color: AppColors.primary, icon: Icons.folder_copy_rounded),
            _StatCard(label: l10n.centerDashboard_pendingRequests, value: '$pending', color: AppColors.amber, icon: Icons.hourglass_empty_rounded),
            _StatCard(label: l10n.centerDashboard_completed, value: '$completed', color: AppColors.success, icon: Icons.check_circle_rounded),
            _StatCard(label: l10n.centerDashboard_totalSpent, value: formatCurrency(context, totalSpent), color: AppColors.cyan, icon: Icons.payments_rounded),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => context.push('/center/study-requests/new'),
                icon: const Icon(Icons.add_rounded),
                label: Text(l10n.centerDashboard_newStudyRequest),
              ),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/center/studies'),
                icon: const Icon(Icons.list_alt_rounded),
                label: Text(l10n.centerDashboard_allStudies),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.gap),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.push('/center/pricing'),
                icon: const Icon(Icons.sell_outlined),
                label: Text(l10n.common_pricing),
              ),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.push('/center/reports'),
                icon: const Icon(Icons.description_outlined),
                label: Text(l10n.common_reports),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.gap),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.push('/center/second-opinions'),
                icon: const Icon(Icons.forum_outlined),
                label: Text(l10n.centerSecondOpinionList_title),
              ),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => context.push('/center/billing'),
                icon: const Icon(Icons.account_balance_wallet_outlined),
                label: Text(l10n.centerBilling_title),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTheme.gap),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => context.push('/center/pending-release'),
            icon: const Icon(Icons.mark_email_unread_outlined),
            label: Text(l10n.patientRelease_title),
          ),
        ),
        const SizedBox(height: AppTheme.spacing),
        const _MarketplaceOverviewCard(),
        const SizedBox(height: 24),
        Text(l10n.centerDashboard_recentStudies,
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (recentStudies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(l10n.centerDashboard_noStudiesYet, style: const TextStyle(color: AppColors.textSecondary)),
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

/// Platform-wide marketplace snapshot (pending/claimed/urgent studies,
/// active radiologists) — a center's-eye view of overall activity, distinct
/// from this center's own stats above. Self-contained/lazy: a failed fetch
/// just leaves this card blank rather than blocking the rest of the
/// dashboard (already loaded via [centerDashboardProvider] by this point).
class _MarketplaceOverviewCard extends StatefulWidget {
  const _MarketplaceOverviewCard();

  @override
  State<_MarketplaceOverviewCard> createState() => _MarketplaceOverviewCardState();
}

class _MarketplaceOverviewCardState extends State<_MarketplaceOverviewCard> {
  late final Future<MarketplaceOverview> _future = SlotsApi().marketplaceOverview();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FutureBuilder<MarketplaceOverview>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();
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
              Text(l10n.centerDashboard_marketplaceTitle,
                  style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 10),
              Row(
                children: [
                  _marketplaceStat('${data.availableStudies}', l10n.centerDashboard_marketplaceAvailable, AppColors.amber),
                  _marketplaceStat('${data.claimedStudies}', l10n.centerDashboard_marketplaceClaimed, AppColors.primary),
                  _marketplaceStat('${data.urgentStudies}', l10n.centerDashboard_marketplaceUrgent, AppColors.danger),
                  _marketplaceStat('${data.availableRadiologists}', l10n.centerDashboard_marketplaceRadiologists, AppColors.success),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _marketplaceStat(String value, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary, fontSize: 10)),
        ],
      ),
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
          // Long values (e.g. "SDG 250,300.00") scale down to one line
          // instead of wrapping and overflowing the fixed-height card.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value,
                maxLines: 1,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      ),
    );
  }
}
