import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

const _privacyPolicyUrl = 'https://sudarad.io/privacy-policy';
const _websiteUrl = 'https://sudarad.io';

/// App info: logo, name, version/build (read from the installed package at
/// runtime via [PackageInfo] — never hand-copied from pubspec.yaml, so it
/// can't drift out of sync with what's actually installed), and links to
/// the website/privacy policy. Reached from Profile.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo? _info;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _info = info);
    });
  }

  Future<void> _checkForUpdates() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _checkingUpdate = true);
    final result = await AppUpdateService.instance.checkAndUpdate();
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    final message = switch (result) {
      AppUpdateCheckResult.unsupported => l10n.about_updateUnsupported,
      AppUpdateCheckResult.upToDate => l10n.about_updateUpToDate,
      AppUpdateCheckResult.updating => l10n.about_updateDownloading,
      AppUpdateCheckResult.readyToInstall => l10n.about_updateReadyToInstall,
      AppUpdateCheckResult.failed => l10n.about_updateCheckFailed,
    };

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(
      content: Text(message),
      action: result == AppUpdateCheckResult.readyToInstall
          ? SnackBarAction(
              label: l10n.about_installUpdate,
              onPressed: () => AppUpdateService.instance.completeFlexibleUpdate(),
            )
          : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final info = _info;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.about_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          const SizedBox(height: 8),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset('assets/images/sudarad_icon.png', width: 80, height: 80),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Sudarad',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textPrimary, fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.about_tagline,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            info == null ? '' : l10n.about_versionLabel(info.version, info.buildNumber),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                _LinkRow(
                  icon: Icons.language_rounded,
                  label: l10n.about_website,
                  onTap: () => launchUrl(Uri.parse(_websiteUrl), mode: LaunchMode.externalApplication),
                ),
                const Divider(height: 1, color: AppColors.border),
                _LinkRow(
                  icon: Icons.privacy_tip_outlined,
                  label: l10n.profile_privacyPolicy,
                  onTap: () => launchUrl(Uri.parse(_privacyPolicyUrl), mode: LaunchMode.externalApplication),
                ),
                const Divider(height: 1, color: AppColors.border),
                _LinkRow(
                  icon: Icons.system_update_rounded,
                  label: l10n.about_checkForUpdates,
                  onTap: _checkingUpdate ? null : _checkForUpdates,
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textMuted),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.about_copyright('${DateTime.now().year}'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
        ],
      )),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _LinkRow({required this.icon, required this.label, required this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.textPrimary),
      title: Text(label, style: const TextStyle(color: AppColors.textPrimary)),
      trailing: trailing ?? const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.textMuted),
      onTap: onTap,
    );
  }
}
