import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/dio_client.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../../l10n/generated/app_localizations.dart';

String _timeAgo(DateTime? time, AppLocalizations l10n) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return l10n.doctorConsultInbox_justNow;
  if (diff.inMinutes < 60) return l10n.doctorConsultInbox_minutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return l10n.doctorConsultInbox_hoursAgo(diff.inHours);
  if (diff.inDays < 30) return l10n.doctorConsultInbox_daysAgo(diff.inDays);
  return l10n.doctorConsultInbox_monthsAgo((diff.inDays / 30).floor());
}

/// Lists referring-doctor consult sessions ([ConsultSession]) awaiting or
/// having received a reply from this radiologist.
class DoctorConsultInboxScreen extends StatefulWidget {
  const DoctorConsultInboxScreen({super.key});

  @override
  State<DoctorConsultInboxScreen> createState() => _DoctorConsultInboxScreenState();
}

class _DoctorConsultInboxScreenState extends State<DoctorConsultInboxScreen> {
  final _api = DoctorConsultApi();

  List<ConsultSession>? _sessions;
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
      final sessions = await _api.mySessions();
      setState(() {
        _sessions = sessions;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyErrorMessage(
            e, fallback: AppLocalizations.of(context)!.doctorConsultInbox_loadError);
        _loading = false;
      });
    }
  }

  Future<void> _open(ConsultSession session) async {
    await context.push('/radiologist/doctor-consult/${session.id}');
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.doctorConsultInbox_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody()),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final sessions = _sessions ?? [];
    if (sessions.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => withCacheBypass(_load),
        child: ListView(
          children: [
            const SizedBox(height: 80),
            EmptyView(
              icon: Icons.medical_information_outlined,
              title: l10n.doctorConsultInbox_emptyTitle,
              subtitle: l10n.doctorConsultInbox_emptySubtitle,
            ),
          ],
        ),
      );
    }
    final active = sessions.where((s) => s.isActive).toList();
    final closed = sessions.where((s) => !s.isActive).toList();
    return RefreshIndicator(
      onRefresh: () => withCacheBypass(_load),
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          for (final session in active)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.gap),
              child: _SessionRow(session: session, onTap: () => _open(session)),
            ),
          if (closed.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(l10n.doctorConsultInbox_closedSessionsCount(closed.length),
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                children: [
                  for (final session in closed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTheme.gap),
                      child: _SessionRow(session: session, onTap: () => _open(session)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final ConsultSession session;
  final VoidCallback onTap;

  const _SessionRow({required this.session, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
            Icon(Icons.circle, size: 8, color: session.isActive ? AppColors.success : AppColors.textMuted),
            const SizedBox(width: AppTheme.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session.doctorName,
                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                  if (session.doctorEmail != null && session.doctorEmail!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(session.doctorEmail!,
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  ],
                  const SizedBox(height: 2),
                  Text(l10n.doctorConsultInbox_updatedLabel(_timeAgo(session.updatedAt, l10n)),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
