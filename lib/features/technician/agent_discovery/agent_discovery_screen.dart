import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/agent_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Technician-only: scans the local network via mDNS for a Sudarad Pi/PC
/// agent ([agentDiscoveryProvider]) and shows its live status. The agent
/// itself is fully autonomous once discovered — this screen is a
/// visibility/troubleshooting aid, not a control surface for uploads.
class AgentDiscoveryScreen extends ConsumerStatefulWidget {
  const AgentDiscoveryScreen({super.key});

  @override
  ConsumerState<AgentDiscoveryScreen> createState() => _AgentDiscoveryScreenState();
}

class _AgentDiscoveryScreenState extends ConsumerState<AgentDiscoveryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(agentDiscoveryProvider.notifier).scan();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(agentDiscoveryProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(agentDiscoveryProvider.notifier).scan(),
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(l10n.agentDiscovery_title,
                    style: const TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (state.scanning)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              else
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: AppColors.primary),
                  onPressed: () => ref.read(agentDiscoveryProvider.notifier).scan(),
                ),
            ],
          ),
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Text(state.error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ],
          const SizedBox(height: 12),
          if (!state.scanning && state.agents.isEmpty)
            EmptyView(
              icon: Icons.router_outlined,
              title: l10n.agentDiscovery_emptyTitle,
              subtitle: l10n.agentDiscovery_emptySubtitle,
            )
          else
            ...state.agents.map((agent) {
              final status = state.statuses[agent.name];
              return Padding(
                padding: const EdgeInsets.only(bottom: AppTheme.gap),
                child: Container(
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
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: status != null ? AppColors.success : AppColors.textMuted,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(agent.name.split('.').first,
                                style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                          ),
                          Text(agent.baseUrl, style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (status != null) ...[
                        Text(l10n.agentDiscovery_agentVersion(status.version),
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(l10n.agentDiscovery_pendingUploads(status.pending),
                            style: TextStyle(
                              color: status.pending > 0 ? AppColors.amber : AppColors.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            )),
                        if (status.unlinked > 0) ...[
                          const SizedBox(height: 4),
                          Text(l10n.agentDiscovery_waitingForRequest(status.unlinked),
                              style: const TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(l10n.agentDiscovery_waitingForRequestHint,
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                        ],
                      ] else
                        Text(l10n.agentDiscovery_unreachable, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
