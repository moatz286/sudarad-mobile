import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/api/auth_api.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/generated/app_localizations.dart';

const _privacyPolicyUrl = 'https://sudarad.io/privacy-policy';

/// Profile screen. Note: the backend has no verified in-app "update
/// name/email" or "change password while signed in" endpoint — only
/// `/auth/forgot-password` (email-based reset) exists, so that's what the
/// password action uses rather than inventing a PATCH that doesn't exist.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeProvider);
    final isArabic = locale.languageCode == 'ar';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.profile_title)),
      body: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          Center(
            child: CircleAvatar(
              radius: 36,
              backgroundColor: AppColors.primary.withValues(alpha: 0.2),
              child: Text(
                user?.initials ?? '?',
                style: const TextStyle(color: AppColors.primary, fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(user?.fullName ?? '',
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          Center(
            child: Text(user?.email ?? '', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ),
          const SizedBox(height: 24),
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
                _row(l10n.profile_role, user?.role.toJson().replaceAll('_', ' ') ?? '—'),
                _row(l10n.profile_emailVerified,
                    user?.emailVerified == true ? l10n.common_yes : l10n.common_no),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.spacing),
          OutlinedButton.icon(
            onPressed: () async {
              if (user == null) return;
              await AuthApi().forgotPassword(user.email);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.profile_passwordResetSent)),
                );
              }
            },
            icon: const Icon(Icons.lock_reset_rounded),
            label: Text(l10n.profile_sendPasswordResetLink),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse(_privacyPolicyUrl), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.privacy_tip_outlined),
            label: Text(l10n.profile_privacyPolicy),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => ref.read(localeProvider.notifier).setLocale(
                  Locale(isArabic ? 'en' : 'ar'),
                ),
            icon: const Icon(Icons.language_rounded),
            label: Text(isArabic ? l10n.common_languageEnglish : l10n.common_languageArabic),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => ref.read(authProvider.notifier).logout(),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.logout_rounded),
            label: Text(l10n.common_logout),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 120, child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
          Expanded(child: Text(value, style: const TextStyle(color: AppColors.textPrimary, fontSize: 13))),
        ],
      ),
    );
  }
}
