import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/collaboration_api.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/radiologist_api.dart';
import '../../../core/models/radiologist.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Lists radiologist-to-radiologist [Consultation]s the current radiologist
/// is party to, as requester or consultant.
class CollaborationInboxScreen extends StatefulWidget {
  const CollaborationInboxScreen({super.key});

  @override
  State<CollaborationInboxScreen> createState() => _CollaborationInboxScreenState();
}

class _CollaborationInboxScreenState extends State<CollaborationInboxScreen> {
  final _api = CollaborationApi();
  final _radiologistApi = RadiologistApi();

  List<Consultation>? _consultations;
  bool _loading = true;
  String? _error;
  String? _myRadiologistId;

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
      final results = await Future.wait([
        _radiologistApi.myProfile(),
        _api.myConsultations(),
      ]);
      setState(() {
        _myRadiologistId = (results[0] as RadiologistProfile).id;
        _consultations = results[1] as List<Consultation>;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(e, fallback: AppLocalizations.of(context)!.collabInbox_loadFailed);
        _loading = false;
      });
    }
  }

  Future<void> _accept(Consultation c) async {
    try {
      await _api.respond(c.id, response: 'Accepted', isResolved: false);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.collabInbox_acceptFailed)));
      }
    }
  }

  Future<void> _openChat(Consultation c) async {
    await context.push('/radiologist/collaboration/${c.id}', extra: {
      'consultation': c,
      'myRadiologistId': _myRadiologistId,
    });
    _load();
  }

  Future<void> _startNew() async {
    final created = await context.push<bool>('/radiologist/collaboration/new');
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(l10n.collabInbox_title),
        actions: [
          IconButton(onPressed: _startNew, icon: const Icon(Icons.add), tooltip: l10n.collabInbox_requestConsultationTooltip),
        ],
      ),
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
    final items = _consultations ?? [];
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(icon: Icons.forum_outlined, title: l10n.collabInbox_emptyTitle),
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
        itemBuilder: (context, index) {
          final c = items[index];
          final isConsultant = c.consultingRadiologist.id == _myRadiologistId;
          final otherParty = isConsultant ? c.requestingRadiologist : c.consultingRadiologist;
          final pendingMyAccept = isConsultant && !c.isResolved && (c.response == null || c.response!.isEmpty);
          final statusLabel = c.isResolved
              ? l10n.collabInbox_statusResolved
              : (c.response != null && c.response!.isNotEmpty ? l10n.collabInbox_statusActive : l10n.collabInbox_statusPending);
          final statusColor = c.isResolved
              ? AppColors.success
              : (c.response != null && c.response!.isNotEmpty ? AppColors.primary : AppColors.amber);
          return InkWell(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            onTap: () => _openChat(c),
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
                        child: Text(otherParty.name.isEmpty ? l10n.collabInbox_defaultRadiologistName : otherParty.name,
                            style: const TextStyle(
                                color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(statusLabel,
                            style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if (c.message != null && c.message!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(c.message!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  ],
                  if (pendingMyAccept) ...[
                    const SizedBox(height: AppTheme.gap),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(onPressed: () => _accept(c), child: Text(l10n.collabInbox_accept)),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
