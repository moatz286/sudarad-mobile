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
import '../../radiologist/second_opinion/second_opinion_list_screen.dart' show secondOpinionStatusColor;
import '../../../core/utils/khartoum_time.dart';

/// Center-admin: lists the second-opinion requests made by the caller's
/// medical center.
class CenterSecondOpinionListScreen extends StatefulWidget {
  const CenterSecondOpinionListScreen({super.key});

  @override
  State<CenterSecondOpinionListScreen> createState() => _CenterSecondOpinionListScreenState();
}

class _CenterSecondOpinionListScreenState extends State<CenterSecondOpinionListScreen> {
  final _api = SecondOpinionApi();
  List<SecondOpinion>? _items;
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
      final items = await _api.center();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.centerSecondOpinionList_loadFailed);
        _loading = false;
      });
    }
  }

  Future<void> _openDetail(SecondOpinion item) async {
    final changed = await context.push<bool>('/center/second-opinions/${item.id}', extra: item);
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.centerSecondOpinionList_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildList(l10n)),
    );
  }

  Widget _buildList(AppLocalizations l10n) {
    final items = _items ?? [];
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(icon: Icons.forum_outlined, title: l10n.centerSecondOpinionList_empty),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppTheme.spacing),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, index) => _CenterSecondOpinionCard(
          item: items[index],
          onTap: () => _openDetail(items[index]),
        ),
      ),
    );
  }
}

class _CenterSecondOpinionCard extends StatelessWidget {
  final SecondOpinion item;
  final VoidCallback onTap;

  const _CenterSecondOpinionCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final statusColor = secondOpinionStatusColor(item.status);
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
                  child: Text(item.modality ?? l10n.secondOpinionDetail_defaultModalityLabel,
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
            if (item.assignedRadiologist != null && item.assignedRadiologist!.name.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(l10n.secondOpinionList_assignedTo(item.assignedRadiologist!.name),
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ],
            if (item.reason != null && item.reason!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(item.reason!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (item.price != null)
                  Text('\$${item.price!.toStringAsFixed(0)}',
                      style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                if (item.price != null && item.requestedAt != null) const SizedBox(width: 8),
                if (item.requestedAt != null)
                  Text(KhartoumDateFormat.MMMd().format(item.requestedAt!),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
