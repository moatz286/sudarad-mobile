import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../dashboard/registrar_dashboard_screen.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Lists every case ([RegistrarCase]) currently assigned to the registrar
/// for drafting a report.
class RegistrarCasesScreen extends ConsumerWidget {
  const RegistrarCasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCases = ref.watch(registrarCasesProvider);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.registrarCases_title)),
      body: RefreshIndicator(
        onRefresh: () => withCacheBypass(() => ref.refresh(registrarCasesProvider.future)),
        child: asyncCases.when(
          loading: () => const LoadingShimmerList(),
          error: (err, __) => ListView(
            children: [
              const SizedBox(height: 80),
              ErrorView(
                message: friendlyErrorMessage(err, fallback: l10n.registrarCases_loadError),
                onRetry: () => ref.invalidate(registrarCasesProvider),
              ),
            ],
          ),
          data: (cases) {
            if (cases.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 80),
                  EmptyView(
                    icon: Icons.assignment_outlined,
                    title: l10n.registrarCases_emptyTitle,
                    subtitle: l10n.registrarCases_emptySubtitle,
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: cases.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) {
                final c = cases[index];
                return RegistrarCaseRow(
                  registrarCase: c,
                  onTap: () => context.push('/registrar/cases/${c.studyId}'),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
