import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../dashboard/registrar_dashboard_screen.dart';

class RegistrarCasesScreen extends ConsumerWidget {
  const RegistrarCasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncCases = ref.watch(registrarCasesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Cases')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(registrarCasesProvider.future),
        child: asyncCases.when(
          loading: () => const LoadingShimmerList(),
          error: (err, __) => ListView(
            children: [
              const SizedBox(height: 80),
              ErrorView(
                message: friendlyErrorMessage(err, fallback: 'Failed to load cases'),
                onRetry: () => ref.invalidate(registrarCasesProvider),
              ),
            ],
          ),
          data: (cases) {
            if (cases.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 80),
                  EmptyView(
                    icon: Icons.assignment_outlined,
                    title: 'No cases assigned yet',
                    subtitle: 'Your specialist will assign cases to you.',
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
