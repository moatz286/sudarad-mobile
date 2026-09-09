import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/generated/app_localizations.dart';

/// Shown whenever [AuthStatus] is `locked` — a valid session exists but
/// biometric app-lock (enabled from Profile) hasn't been passed yet this
/// launch/resume. The router keeps the user pinned here until [unlock]
/// succeeds (see app_router.dart). Also offers an email/password fallback
/// (via the existing [AuthNotifier.login]) for when biometrics won't
/// cooperate — a broken/dirty sensor must never be a hard lockout for an
/// already-authenticated user.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _checking = false;
  bool _failed = false;

  bool _showPasswordFallback = false;
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submittingPassword = false;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    // Prompt immediately on arrival — the user shouldn't have to tap a
    // button first the very first time they see this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _attemptUnlock());
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _attemptUnlock() async {
    setState(() {
      _checking = true;
      _failed = false;
    });
    final ok = await ref.read(authProvider.notifier).unlock();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _failed = !ok;
    });
  }

  Future<void> _submitPassword() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submittingPassword = true;
      _passwordError = null;
    });
    try {
      await ref.read(authProvider.notifier).login(
            _emailController.text.trim(),
            _passwordController.text,
          );
      // Navigation happens automatically via the router's redirect logic
      // once authProvider's state flips to authenticated.
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _passwordError = ref.read(authProvider).error ?? AppLocalizations.of(context)!.auth_loginFailedGeneric;
      });
    } finally {
      if (mounted) setState(() => _submittingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _showPasswordFallback ? Icons.lock_person_outlined : Icons.lock_outline,
                    size: 56,
                    color: AppColors.primary,
                  ),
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
                  if (!_showPasswordFallback) ...[
                    if (_checking)
                      const CircularProgressIndicator(color: AppColors.primary)
                    else ...[
                      if (_failed) ...[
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
                        onPressed: () => setState(() => _showPasswordFallback = true),
                        child: Text(l10n.auth_useEmailPasswordInstead),
                      ),
                    ],
                  ] else
                    Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_passwordError != null) ...[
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
                                    child: Text(
                                      _passwordError!,
                                      style: const TextStyle(color: AppColors.danger, fontSize: 13),
                                    ),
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
                            onFieldSubmitted: (_) => _submitPassword(),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: _submittingPassword ? null : _submitPassword,
                            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                            child: _submittingPassword
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(l10n.auth_signIn),
                          ),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: () => setState(() => _showPasswordFallback = false),
                            icon: const Icon(Icons.fingerprint),
                            label: Text(l10n.auth_unlock),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
