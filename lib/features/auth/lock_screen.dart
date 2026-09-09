import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/generated/app_localizations.dart';

/// Shown whenever [AuthStatus] is `locked` — a valid session exists but
/// biometric app-lock (enabled from Profile) hasn't been passed yet this
/// launch/resume. The router keeps the user pinned here until [unlock]
/// succeeds (see app_router.dart).
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _checking = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    // Prompt immediately on arrival — the user shouldn't have to tap a
    // button first the very first time they see this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _attemptUnlock());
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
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
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
