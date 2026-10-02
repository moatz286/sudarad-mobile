import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/second_opinion_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/utils/khartoum_time.dart';

/// Shared status-to-color mapping for second-opinion status badges, used by
/// both this list and [SecondOpinionDetailScreen].
Color secondOpinionStatusColor(String status) {
  switch (status) {
    case 'PENDING':
      return AppColors.amber;
    case 'ACCEPTED':
      return AppColors.primary;
    case 'IN_PROGRESS':
      return AppColors.indigo;
    case 'COMPLETED':
      return AppColors.success;
    case 'REJECTED':
      return AppColors.danger;
    case 'EXPIRED':
    default:
      return AppColors.textMuted;
  }
}

/// Lists second-opinion requests available to accept, and the ones the
/// current radiologist has already accepted/completed, in tabs.
class SecondOpinionListScreen extends StatefulWidget {
  const SecondOpinionListScreen({super.key});

  @override
  State<SecondOpinionListScreen> createState() => _SecondOpinionListScreenState();
}

class _SecondOpinionListScreenState extends State<SecondOpinionListScreen> {
  final _api = SecondOpinionApi();

  List<SecondOpinion>? _available;
  bool _availableLoading = true;
  String? _availableError;

  List<SecondOpinion>? _mine;
  bool _mineLoading = true;
  String? _mineError;

  @override
  void initState() {
    super.initState();
    _loadAvailable();
    _loadMine();
  }

  Future<void> _loadAvailable() async {
    setState(() {
      _availableLoading = true;
      _availableError = null;
    });
    try {
      final items = await _api.available();
      setState(() {
        _available = items;
        _availableLoading = false;
      });
    } catch (e) {
      setState(() {
        _availableError = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.secondOpinionList_loadAvailableFailed);
        _availableLoading = false;
      });
    }
  }

  Future<void> _loadMine() async {
    setState(() {
      _mineLoading = true;
      _mineError = null;
    });
    try {
      final items = await _api.myOpinions();
      setState(() {
        _mine = items;
        _mineLoading = false;
      });
    } catch (e) {
      setState(() {
        _mineError = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.secondOpinionList_loadMineFailed);
        _mineLoading = false;
      });
    }
  }

  Future<void> _openDetail(SecondOpinion item) async {
    final changed = await context.push<bool>('/radiologist/second-opinions/${item.id}', extra: item);
    if (changed == true) {
      _loadAvailable();
      _loadMine();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(l10n.secondOpinionList_title),
          bottom: TabBar(
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: l10n.secondOpinionList_tabAvailable),
              Tab(text: l10n.secondOpinionList_tabMyOpinions),
            ],
          ),
        ),
        // SafeArea: standalone pushed route (not inside RoleShell, which
        // already wraps its own body), so this screen's scrollable content
        // needs its own bottom inset to avoid a 3-button system nav bar on
        // edge-to-edge devices.
        body: SafeArea(child: TabBarView(
          children: [
            _buildList(
              loading: _availableLoading,
              error: _availableError,
              items: _available,
              onRetry: _loadAvailable,
              onRefresh: () => withCacheBypass(_loadAvailable),
              emptyTitle: l10n.secondOpinionList_emptyAvailable,
            ),
            _buildList(
              loading: _mineLoading,
              error: _mineError,
              items: _mine,
              onRetry: _loadMine,
              onRefresh: () => withCacheBypass(_loadMine),
              emptyTitle: l10n.secondOpinionList_emptyMine,
            ),
          ],
        )),
      ),
    );
  }

  Widget _buildList({
    required bool loading,
    required String? error,
    required List<SecondOpinion>? items,
    required VoidCallback onRetry,
    required Future<void> Function() onRefresh,
    required String emptyTitle,
  }) {
    if (loading) return const LoadingShimmerList();
    if (error != null) return ErrorView(message: error, onRetry: onRetry);
    final list = items ?? [];
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: list.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                EmptyView(icon: Icons.forum_outlined, title: emptyTitle),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppTheme.spacing),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
              itemBuilder: (context, index) => _SecondOpinionCard(
                item: list[index],
                onTap: () => _openDetail(list[index]),
              ),
            ),
    );
  }
}

class _SecondOpinionCard extends StatelessWidget {
  final SecondOpinion item;
  final VoidCallback onTap;

  const _SecondOpinionCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final statusColor = secondOpinionStatusColor(item.status);
    final expired = item.isExpired;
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.modality ?? l10n.secondOpinionList_defaultModalityLabel,
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                ),
                if (item.priority == 'URGENT')
                  Container(
                    margin: const EdgeInsetsDirectional.only(end: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(l10n.secondOpinionList_urgentBadge,
                        style: const TextStyle(color: AppColors.danger, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(item.status,
                      style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(item.requestingCenter.name,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            if (item.reason != null && item.reason!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(item.reason!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
            if (item.assignedRadiologist != null && item.assignedRadiologist!.name.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(l10n.secondOpinionList_assignedTo(item.assignedRadiologist!.name),
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (item.price != null)
                  Text('\$${item.price!.toStringAsFixed(0)}',
                      style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                if (item.price != null && item.expiresAt != null) const SizedBox(width: 8),
                if (item.expiresAt != null)
                  Text(
                    expired
                        ? l10n.secondOpinionList_expired
                        : l10n.secondOpinionList_expiresOn(KhartoumDateFormat.MMMd().format(item.expiresAt!)),
                    style: TextStyle(
                        color: expired ? AppColors.danger : AppColors.textMuted, fontSize: 11),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
