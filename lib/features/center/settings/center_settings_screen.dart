import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/centers_api.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../core/widgets/loading_shimmer.dart';

class CenterSettingsScreen extends ConsumerStatefulWidget {
  const CenterSettingsScreen({super.key});

  @override
  ConsumerState<CenterSettingsScreen> createState() => _CenterSettingsScreenState();
}

class _CenterSettingsScreenState extends ConsumerState<CenterSettingsScreen> {
  final _api = CentersApi();
  MedicalCenter? _center;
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
      final center = await _api.myCenter();
      setState(() {
        _center = center;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Failed to load center profile';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final technicianMode = ref.watch(authProvider).technicianMode;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Settings')),
      body: _loading
          ? const LoadingShimmerList(itemCount: 3)
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.all(AppTheme.spacing),
                  children: [
                    _sectionCard('Center profile', [
                      _row('Name', _center?.name ?? '—'),
                      _row('Address', _center?.address ?? '—'),
                      _row('Phone', _center?.phone ?? '—'),
                      _row('Verified', _center?.isVerified == true ? 'Yes' : 'Pending verification'),
                    ]),
                    const SizedBox(height: AppTheme.gap),
                    _sectionCard('Account', [
                      _row('Signed in as', user?.fullName ?? '—'),
                      _row('Email', user?.email ?? '—'),
                    ]),
                    const SizedBox(height: AppTheme.gap),
                    Container(
                      padding: const EdgeInsets.all(AppTheme.spacing),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Technician mode',
                                    style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                                SizedBox(height: 2),
                                Text('Switch to the scanner-side workflow on this device',
                                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                              ],
                            ),
                          ),
                          Switch(
                            value: technicianMode,
                            onChanged: (value) async {
                              await ref.read(authProvider.notifier).setTechnicianMode(value);
                              if (context.mounted) {
                                context.go(value ? '/technician/dashboard' : '/center/dashboard');
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppTheme.spacing),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).logout();
                      },
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                      icon: const Icon(Icons.logout_rounded),
                      label: const Text('Logout'),
                    ),
                  ],
                ),
    );
  }

  Widget _sectionCard(String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacing),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 100, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13))),
        ],
      ),
    );
  }
}
