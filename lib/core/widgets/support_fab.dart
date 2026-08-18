import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/dio_client.dart';
import '../providers/support_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

const _whatsappGreen = Color(0xFF25D366);
const _supportWhatsappNumber = '249000000000'; // configured centrally on the backend; placeholder deep link target

/// Global support entry point — small FAB shown on every role shell screen
/// (mounted from [RoleShell]), except login/splash/DICOM viewer per spec.
/// Tapping it opens [SupportBottomSheet]. Reuses the same badge styling as
/// the notification bell.
class SupportFab extends ConsumerWidget {
  const SupportFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final openCount = ref.watch(supportBadgeProvider).openTicketCount;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        FloatingActionButton(
          heroTag: 'support_fab',
          backgroundColor: _whatsappGreen,
          onPressed: () => _showSupportSheet(context),
          child: const Icon(Icons.support_agent_rounded, color: Colors.white),
        ),
        if (openCount > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                openCount > 9 ? '9+' : '$openCount',
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  void _showSupportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _SupportBottomSheet(),
    );
  }
}

class _SupportBottomSheet extends StatefulWidget {
  const _SupportBottomSheet();

  @override
  State<_SupportBottomSheet> createState() => _SupportBottomSheetState();
}

class _SupportBottomSheetState extends State<_SupportBottomSheet> {
  bool? _systemHealthy;

  @override
  void initState() {
    super.initState();
    _checkHealth();
  }

  Future<void> _checkHealth() async {
    try {
      final dio = DioClient.instance.dio;
      final response = await dio.get('/health', options: Options(extra: {'skipAuth': true}));
      if (mounted) setState(() => _systemHealthy = response.statusCode == 200);
    } catch (_) {
      if (mounted) setState(() => _systemHealthy = false);
    }
  }

  void _openWhatsapp() {
    launchUrl(Uri.parse('https://wa.me/$_supportWhatsappNumber'), mode: LaunchMode.externalApplication);
  }

  void _callSupport() {
    launchUrl(Uri.parse('tel:+$_supportWhatsappNumber'));
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.35,
      maxChildSize: 0.8,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
            const Padding(
              padding: EdgeInsets.all(AppTheme.spacing),
              child: Row(
                children: [
                  Text('Support',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacing),
                children: [
                  _SupportOption(
                    icon: Icons.chat_rounded,
                    iconColor: _whatsappGreen,
                    title: 'WhatsApp',
                    subtitle: 'Chat with support directly',
                    onTap: _openWhatsapp,
                  ),
                  const SizedBox(height: AppTheme.gap),
                  _SupportOption(
                    icon: Icons.confirmation_number_rounded,
                    iconColor: AppColors.primary,
                    title: 'My Tickets',
                    subtitle: 'View your support requests',
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push('/support/tickets');
                    },
                  ),
                  const SizedBox(height: AppTheme.gap),
                  _SupportOption(
                    icon: Icons.report_problem_rounded,
                    iconColor: AppColors.amber,
                    title: 'Report Problem',
                    subtitle: 'Something not working right?',
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push('/support/new');
                    },
                  ),
                  const SizedBox(height: AppTheme.gap),
                  _SupportOption(
                    icon: Icons.menu_book_rounded,
                    iconColor: AppColors.indigo,
                    title: 'Help Center',
                    subtitle: 'Browse guides and FAQs',
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push('/support/help');
                    },
                  ),
                  const SizedBox(height: AppTheme.gap),
                  _SupportOption(
                    icon: Icons.call_rounded,
                    iconColor: AppColors.danger,
                    title: 'Call Support',
                    subtitle: 'For urgent issues',
                    onTap: _callSupport,
                  ),
                  const SizedBox(height: AppTheme.spacing),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: _systemHealthy == null
                              ? AppColors.textMuted
                              : (_systemHealthy! ? AppColors.success : AppColors.danger),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        _systemHealthy == null
                            ? 'Checking system status…'
                            : (_systemHealthy! ? 'All systems operational' : 'System status unavailable'),
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTheme.spacing),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SupportOption extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SupportOption({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.15), shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                  Text(subtitle, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
