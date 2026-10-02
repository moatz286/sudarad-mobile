import 'package:flutter/material.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/slots_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Radiologist: today's slot usage/active studies plus a day-by-day claim
/// history — richer detail than the plain remaining-slots count shown
/// elsewhere (dashboard, profile).
class SlotsScreen extends StatefulWidget {
  const SlotsScreen({super.key});

  @override
  State<SlotsScreen> createState() => _SlotsScreenState();
}

class _SlotsScreenState extends State<SlotsScreen> {
  final _api = SlotsApi();
  SlotUtilization? _utilization;
  SlotHistory? _history;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([_api.utilization(), _api.history()]);
      if (!mounted) return;
      setState(() {
        _utilization = results[0] as SlotUtilization;
        _history = results[1] as SlotHistory;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.slots_loadError);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.slots_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(
        child: _loading
            ? const LoadingShimmerList()
            : _error != null
                ? ErrorView(message: _error!, onRetry: _load)
                : RefreshIndicator(onRefresh: () => withCacheBypass(_load), child: _buildBody()),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final u = _utilization!;
    final h = _history!;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        Row(
          children: [
            Expanded(
              child: _statCard(u.availableSlots.toString(), l10n.slots_available, AppColors.success, Icons.event_available_rounded),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: _statCard(u.usedSlots.toString(), l10n.slots_used, AppColors.primary, Icons.assignment_rounded),
            ),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: _statCard(u.completedToday.toString(), l10n.slots_completedToday, AppColors.cyan, Icons.check_circle_rounded),
            ),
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
              _row(l10n.slots_totalCapacity, l10n.slots_capacityBreakdown(u.baseSlots, u.registrarBonusSlots)),
              _row(l10n.slots_utilizationRate, '${u.utilizationRate.toStringAsFixed(0)}%'),
              _row(l10n.slots_tier, u.tier),
            ],
          ),
        ),
        if (u.activeStudies.isNotEmpty) ...[
          const SizedBox(height: AppTheme.spacing),
          Text(l10n.slots_activeStudiesTitle,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: AppTheme.gap),
          for (final claim in u.activeStudies) _activeStudyRow(claim),
        ],
        const SizedBox(height: AppTheme.spacing),
        Text(l10n.slots_historyTitle(h.totalClaims, h.totalCompletions),
            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: AppTheme.gap),
        for (final day in h.dailyStats.reversed)
          if (day.claims > 0 || day.completions > 0) _historyRow(day),
      ],
    );
  }

  Widget _statCard(String value, String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _activeStudyRow(Map<String, dynamic> claim) {
    final study = claim['study'] as Map<String, dynamic>? ?? {};
    final center = study['center'] as Map<String, dynamic>?;
    final modality = study['modality'] as String? ?? '';
    final centerName = center?['name'] as String? ?? '';
    final deadline = study['deadline'] != null ? DateTime.tryParse(study['deadline'] as String) : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$modality — $centerName', style: const TextStyle(color: AppColors.textPrimary, fontSize: 13)),
                if (deadline != null)
                  Text(KhartoumDateFormat('MMM d, h:mm a').format(deadline),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyRow(SlotHistoryDay day) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 76, child: Text(KhartoumDateFormat('MMM d').format(day.date), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: day.claims.clamp(0, 10) + 1,
                  child: Container(height: 8, decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(4))),
                ),
                const SizedBox(width: 4),
                Expanded(
                  flex: 20 - day.claims.clamp(0, 10),
                  child: const SizedBox(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${day.claims}/${day.completions}', style: const TextStyle(color: AppColors.textPrimary, fontSize: 12)),
        ],
      ),
    );
  }
}
