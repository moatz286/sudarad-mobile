import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/locale_provider.dart';
import '../../core/services/biometric_auth_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/generated/app_localizations.dart';

/// Email/password login form (`/login`). Also doubles as the biometric
/// unlock screen: when a dormant, already-authenticated session exists
/// ([AuthStatus.locked] — set on cold start with biometric app-lock on, or
/// on resume-from-background), this shows a fingerprint prompt first
/// instead of the form, with a fallback to type the password anyway. On
/// success, [AuthNotifier.login]/[AuthNotifier.unlock] update auth state and
/// the router's redirect takes over from there.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  bool _checkingBiometric = false;
  bool _biometricFailed = false;
  // Lets a locked session's owner type their password instead of unlocking
  // with biometrics — the same escape hatch the old dedicated lock screen
  // offered when a sensor won't cooperate.
  bool _showFormInstead = false;

  // Fingerprint sign-in (works with no session at all, unlike the unlock
  // above; turned on from Profile/Settings via BiometricSignInTile):
  // [_biometricEmail] is the account it's set up for, null if it isn't.
  bool _biometricSupported = false;
  String? _biometricEmail;

  @override
  void initState() {
    super.initState();
    final savedEmail = StorageService.instance.savedEmail;
    if (savedEmail != null) {
      _emailController.text = savedEmail;
    }
    // Every path into a locked session while landing on this screen is a
    // fresh mount (cold start, resume-from-background on an authenticated
    // screen, or Profile's "Lock" action all navigate here from elsewhere),
    // so checking once at mount — rather than reacting to state
    // transitions — is enough to prompt immediately.
    if (ref.read(authProvider).status == AuthStatus.locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _attemptUnlock());
    }
    _loadBiometricSignIn();
  }

  Future<void> _loadBiometricSignIn() async {
    final supported = await BiometricAuthService.instance.isSupported();
    final email = await StorageService.instance.getBiometricEmail();
    if (!mounted) return;
    setState(() {
      _biometricSupported = supported;
      _biometricEmail = email;
    });
    // With a remembered email, skip straight to the password field — the
    // whole point of remembering it is not making the user retype it. Not
    // when fingerprint sign-in is set up, though: the keyboard would cover
    // the fingerprint button, which is the quicker way in.
    final fingerprintReady = supported && email != null;
    if (_emailController.text.isNotEmpty && !fingerprintReady) {
      _passwordFocusNode.requestFocus();
    }
  }

  Future<void> _biometricSignIn() async {
    final l10n = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).loginWithBiometric(reason: l10n.auth_biometricSignInReason);
    } catch (_) {
      if (!mounted) return;
      // loginWithBiometric drops credentials the server rejected.
      final stillSaved = await StorageService.instance.getBiometricEmail();
      if (!mounted) return;
      setState(() {
        _error = stillSaved == null
            ? l10n.auth_biometricCredentialsExpired
            : (ref.read(authProvider).error ?? l10n.auth_loginFailedGeneric);
        _biometricEmail = stillSaved;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _attemptUnlock() async {
    setState(() {
      _checkingBiometric = true;
      _biometricFailed = false;
    });
    final ok = await ref.read(authProvider.notifier).unlock(
          reason: AppLocalizations.of(context)!.auth_lockSubtitle,
        );
    if (!mounted) return;
    setState(() {
      _checkingBiometric = false;
      _biometricFailed = !ok;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      await ref.read(authProvider.notifier).login(email, password);
      await StorageService.instance.setSavedEmail(email);
      if (_biometricEmail == email) {
        // Refresh a password changed since it was saved.
        await StorageService.instance.saveBiometricCredentials(email, password);
      } else if (_biometricEmail != null) {
        // A different account signed in on this device — the previous
        // account's saved sign-in must not stay one fingerprint away.
        await StorageService.instance.clearBiometricCredentials();
      }
      // Navigation happens automatically via the router's redirect logic
      // once authProvider's state flips to authenticated.
    } catch (_) {
      setState(() {
        _error = ref.read(authProvider).error ??
            AppLocalizations.of(context)!.auth_loginFailedGeneric;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeProvider);
    final isArabic = locale.languageCode == 'ar';
    final status = ref.watch(authProvider.select((s) => s.status));
    final showBiometricFirst = status == AuthStatus.locked && !_showFormInstead;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Stack(
          children: [
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: TextButton.icon(
                onPressed: () => ref.read(localeProvider.notifier).setLocale(
                      Locale(isArabic ? 'en' : 'ar'),
                    ),
                icon: const Icon(Icons.language_rounded, size: 18, color: AppColors.textSecondary),
                label: Text(
                  isArabic ? l10n.common_languageEnglish : l10n.common_languageArabic,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: showBiometricFirst ? _buildBiometricSection(l10n) : _buildFormSection(l10n, status),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBiometricSection(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.lock_outline, size: 56, color: AppColors.primary),
        const SizedBox(height: 16),
        Text(
          l10n.auth_lockTitle,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.auth_lockSubtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 32),
        if (_checkingBiometric)
          const CircularProgressIndicator(color: AppColors.primary)
        else ...[
          if (_biometricFailed) ...[
            Text(l10n.auth_unlockFailed, style: const TextStyle(color: AppColors.danger)),
            const SizedBox(height: 16),
          ],
          ElevatedButton.icon(
            onPressed: _attemptUnlock,
            icon: const Icon(Icons.fingerprint),
            label: Text(l10n.auth_unlock),
          ),
          const SizedBox(height: 20),
          TextButton(
            onPressed: () => setState(() => _showFormInstead = true),
            child: Text(l10n.auth_useEmailPasswordInstead),
          ),
        ],
      ],
    );
  }

  Widget _buildFormSection(AppLocalizations l10n, AuthStatus status) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/images/sudarad_icon.png', width: 64, height: 64),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.auth_loginWelcomeBack,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.auth_loginSubtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 32),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
                border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: l10n.common_email,
              prefixIcon: const Icon(Icons.mail_outline_rounded, color: AppColors.textSecondary),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return l10n.auth_emailRequired;
              if (!value.contains('@')) return l10n.auth_emailInvalid;
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            obscureText: _obscurePassword,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: l10n.common_password,
              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.textSecondary),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return l10n.auth_passwordRequired;
              if (value.length < 6) return l10n.auth_passwordTooShort;
              return null;
            },
            onFieldSubmitted: (_) => _submit(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push('/forgot-password'),
              child: Text(l10n.auth_forgotPasswordLink),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(l10n.auth_signIn),
          ),
          if (_biometricSupported && _biometricEmail != null && status != AuthStatus.locked) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _submitting ? null : _biometricSignIn,
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(l10n.auth_signInWithBiometric),
                  const SizedBox(width: 10),
                  const Icon(Icons.fingerprint, size: 26),
                ],
              ),
            ),
          ],
          if (status == AuthStatus.locked) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => setState(() => _showFormInstead = false),
              icon: const Icon(Icons.fingerprint),
              label: Text(l10n.auth_unlock),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                l10n.auth_dontHaveAccount,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              TextButton(
                onPressed: () => context.go('/signup'),
                child: Text(l10n.auth_signUp),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
