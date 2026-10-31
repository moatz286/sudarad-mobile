import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/user.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/locale_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/generated/app_localizations.dart';

/// User registration form (`/signup`). Collects account details, performs
/// client validation, and submits to [AuthNotifier.signUp]. On success, auth
/// state flips to authenticated and router redirect routes to home.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _lastNameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  final _confirmPasswordFocusNode = FocusNode();

  UserRole? _selectedRole;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    _lastNameFocusNode.dispose();
    _emailFocusNode.dispose();
    _phoneFocusNode.dispose();
    _passwordFocusNode.dispose();
    _confirmPasswordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRole == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).signUp(
            firstName: _firstNameController.text.trim(),
            lastName: _lastNameController.text.trim(),
            email: _emailController.text.trim(),
            password: _passwordController.text,
            role: _selectedRole!,
            phone: _phoneController.text.trim(),
          );
      // Navigation is triggered automatically via GoRouter redirect on state change
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = ref.read(authProvider).error ??
            AppLocalizations.of(context)!.auth_signUpFailedGeneric;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _getRoleLabel(AppLocalizations l10n, UserRole role) {
    switch (role) {
      case UserRole.radiologist:
        return l10n.auth_roleRadiologist;
      case UserRole.medicalCenterAdmin:
        return l10n.auth_roleMedicalCenterAdmin;
      case UserRole.registrar:
        return l10n.auth_roleRegistrar;
      case UserRole.systemAdmin:
      case UserRole.accountant:
      case UserRole.supportAgent:
        return role.name;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeProvider);
    final isArabic = locale.languageCode == 'ar';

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
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: _buildForm(l10n),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm(AppLocalizations l10n) {
    final availableRoles = [
      UserRole.radiologist,
      UserRole.medicalCenterAdmin,
      UserRole.registrar,
    ];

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
            l10n.auth_signUpTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.auth_signUpSubtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 28),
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
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: _firstNameController,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: l10n.common_firstName,
                    prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.textSecondary),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return l10n.auth_firstNameRequired;
                    return null;
                  },
                  onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_lastNameFocusNode),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lastNameController,
                  focusNode: _lastNameFocusNode,
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: l10n.common_lastName,
                    prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.textSecondary),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return l10n.auth_lastNameRequired;
                    return null;
                  },
                  onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_emailFocusNode),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _emailController,
            focusNode: _emailFocusNode,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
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
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_phoneFocusNode),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _phoneController,
            focusNode: _phoneFocusNode,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: l10n.common_phoneOptional,
              prefixIcon: const Icon(Icons.phone_outlined, color: AppColors.textSecondary),
            ),
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_passwordFocusNode),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<UserRole>(
            initialValue: _selectedRole,
            style: const TextStyle(color: AppColors.textPrimary),
            dropdownColor: AppColors.surface,
            decoration: InputDecoration(
              labelText: l10n.auth_selectRole,
              prefixIcon: const Icon(Icons.badge_outlined, color: AppColors.textSecondary),
            ),
            items: availableRoles.map((role) {
              return DropdownMenuItem<UserRole>(
                value: role,
                child: Text(_getRoleLabel(l10n, role)),
              );
            }).toList(),
            onChanged: (value) => setState(() => _selectedRole = value),
            validator: (value) {
              if (value == null) return l10n.auth_roleRequired;
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocusNode,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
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
            onFieldSubmitted: (_) => FocusScope.of(context).requestFocus(_confirmPasswordFocusNode),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmPasswordController,
            focusNode: _confirmPasswordFocusNode,
            obscureText: _obscureConfirmPassword,
            textInputAction: TextInputAction.done,
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              labelText: l10n.common_confirmPassword,
              prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.textSecondary),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return l10n.auth_confirmPasswordRequired;
              if (value != _passwordController.text) return l10n.auth_passwordsDoNotMatch;
              return null;
            },
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(l10n.auth_signUp),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                l10n.auth_alreadyHaveAccount,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              TextButton(
                onPressed: () => context.go('/login'),
                child: Text(l10n.auth_signIn),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
