import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/doctor_consult_api.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

String _timeAgo(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  return '${(diff.inDays / 30).floor()}mo ago';
}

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
        _error = friendlyErrorMessage(e, fallback: 'Failed to load doctor consultations');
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Doctor Consultations')),
      body: _loading
          ? const LoadingShimmerList()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    final sessions = _sessions ?? [];
    if (sessions.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            EmptyView(
              icon: Icons.medical_information_outlined,
              title: 'No doctor consultation sessions yet',
              subtitle: 'Doctors can start a session by scanning the QR code on any of your reports.',
            ),
          ],
        ),
      );
    }
    final active = sessions.where((s) => s.isActive).toList();
    final closed = sessions.where((s) => !s.isActive).toList();
    return RefreshIndicator(
      onRefresh: _load,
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
                title: Text('${closed.length} closed session${closed.length == 1 ? '' : 's'}',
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
                  Text('Updated ${_timeAgo(session.updatedAt)}',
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
