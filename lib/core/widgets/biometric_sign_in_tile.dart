import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/generated/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../services/biometric_auth_service.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// The only place fingerprint sign-in can be turned on (the login form just
/// offers the fingerprint button once it is). Shown in Profile for every
/// role and in the center Settings tab.
///
/// Signing in needs the password saved, which the app never has once logged
/// in — so turning it on asks for it. It isn't checked against the server;
/// a wrong one just fails the first fingerprint sign-in, which then drops it
/// (see [AuthNotifier.loginWithBiometric]).
class BiometricSignInTile extends ConsumerStatefulWidget {
  const BiometricSignInTile({super.key});

  @override
  ConsumerState<BiometricSignInTile> createState() => _BiometricSignInTileState();
}

class _BiometricSignInTileState extends ConsumerState<BiometricSignInTile> {
  bool? _supported;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    final email = ref.read(authProvider).user?.email;
    BiometricAuthService.instance.isSupported().then((supported) {
      if (mounted) setState(() => _supported = supported);
    });
    StorageService.instance.getBiometricEmail().then((saved) {
      if (mounted) setState(() => _enabled = saved != null && saved == email);
    });
  }

  Future<void> _toggle(bool value, AppLocalizations l10n) async {
    if (!value) {
      await StorageService.instance.clearBiometricCredentials();
      if (mounted) setState(() => _enabled = false);
      return;
    }
    final email = ref.read(authProvider).user?.email;
    if (email == null) return;
    final password = await _askPassword(l10n);
    if (password == null || password.isEmpty || !mounted) return;
    final ok = await ref.read(authProvider.notifier).verifyBiometric(reason: l10n.auth_biometricSignInReason);
    if (!ok) return;
    await StorageService.instance.saveBiometricCredentials(email, password);
    if (mounted) setState(() => _enabled = true);
  }

  Future<String?> _askPassword(AppLocalizations l10n) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(l10n.profile_biometricSignIn, style: const TextStyle(color: AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.profile_biometricSignInPasswordPrompt, style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(labelText: l10n.common_password),
              onSubmitted: (v) => Navigator.of(context).pop(v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.common_cancel)),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(controller.text), child: Text(l10n.common_save)),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: SwitchListTile(
        activeThumbColor: AppColors.primary,
        secondary: const Icon(Icons.fingerprint, color: AppColors.textPrimary),
        title: Text(l10n.profile_biometricSignIn, style: const TextStyle(color: AppColors.textPrimary)),
        subtitle: Text(
          _supported == false ? l10n.profile_biometricNotSupported : l10n.profile_biometricSignInSubtitle,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        value: _enabled,
        onChanged: _supported == false ? null : (value) => _toggle(value, l10n),
      ),
    );
  }
}
