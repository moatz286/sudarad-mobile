import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/registrar_api.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Fetches the registrar's assigned cases for the dashboard preview.
final registrarCasesProvider = FutureProvider.autoDispose<List<RegistrarCase>>((ref) {
  return RegistrarApi().getMyCases();
});

/// Registrar home: overview of currently-assigned cases.
class RegistrarDashboardScreen extends ConsumerWidget {
  const RegistrarDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCases = ref.watch(registrarCasesProvider);
    final user = ref.watch(authProvider).user;
    final l10n = AppLocalizations.of(context)!;

    return RefreshIndicator(
      onRefresh: () => withCacheBypass(() => ref.refresh(registrarCasesProvider.future)),
      child: asyncCases.when(
        loading: () => const LoadingShimmerList(),
        error: (err, __) => ListView(
          children: [
            const SizedBox(height: 80),
            ErrorView(
              message: friendlyErrorMessage(err, fallback: l10n.registrarDashboard_loadError),
              onRetry: () => ref.invalidate(registrarCasesProvider),
            ),
          ],
        ),
        data: (cases) {
          final inProgress = cases
              .where((c) => c.study.status == 'PENDING' || c.study.status == 'IN_PROGRESS')
              .length;
          final completed = cases.where((c) => c.study.status == 'COMPLETED').length;
          final recent = cases.take(5).toList();

          return ListView(
            padding: const EdgeInsets.all(AppTheme.spacing),
            children: [
              Text(l10n.registrarDashboard_welcomeMessage(user?.firstName ?? ''),
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppTheme.spacing),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: AppTheme.gap,
                crossAxisSpacing: AppTheme.gap,
                childAspectRatio: 1.2,
                children: [
                  _statTile(l10n.registrarDashboard_assignedLabel, '${cases.length}', AppColors.primary,
                      Icons.assignment_outlined),
                  _statTile(l10n.registrarDashboard_inProgressLabel, '$inProgress', AppColors.amber,
                      Icons.pending_actions_rounded),
                  _statTile(l10n.registrarDashboard_completedLabel, '$completed', AppColors.success,
                      Icons.check_circle_rounded),
                ],
              ),
              const SizedBox(height: AppTheme.gap),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/profile'),
                  icon: const Icon(Icons.badge_outlined),
                  label: Text(l10n.registrarDashboard_myProfile),
                ),
              ),
              const SizedBox(height: 24),
              Text(l10n.registrarDashboard_recentCases,
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(l10n.registrarDashboard_noCasesMessage,
                      style: const TextStyle(color: AppColors.textSecondary)),
                )
              else
                ...recent.map((c) => Padding(
                      padding: const EdgeInsets.only(bottom: AppTheme.gap),
                      child: RegistrarCaseRow(
                        registrarCase: c,
                        onTap: () => context.push('/registrar/cases/${c.studyId}'),
                      ),
                    )),
            ],
          );
        },
      ),
    );
  }

  Widget _statTile(String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class RegistrarCaseRow extends StatelessWidget {
  final RegistrarCase registrarCase;
  final VoidCallback onTap;

  const RegistrarCaseRow({super.key, required this.registrarCase, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final study = registrarCase.study;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppTheme.spacing),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            if (study.modality != null) ...[
              ModalityBadge(modality: study.modality!),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(study.patientName,
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                  if (study.centerName != null) ...[
                    const SizedBox(height: 2),
                    Text(study.centerName!,
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  ],
                ],
              ),
            ),
            StatusBadge.forStatus(study.status, l10n),
          ],
        ),
      ),
    );
  }
}
