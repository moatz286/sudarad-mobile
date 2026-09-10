import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/models/user.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/locale_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/agent_health_ping_service.dart';
import 'core/theme/app_theme.dart';
import 'l10n/generated/app_localizations.dart';

/// Root widget: wires up the router, locale, and dark-only theme, and
/// starts/stops [AgentHealthPingService] in response to auth state changes
/// (only relevant for a logged-in medical-center-admin account). Also
/// re-locks an authenticated session when the app resumes from the
/// background — biometric app-lock is meaningless if it only ever fires
/// once at cold start.
class SudaradApp extends ConsumerStatefulWidget {
  const SudaradApp({super.key});

  @override
  ConsumerState<SudaradApp> createState() => _SudaradAppState();
}

class _SudaradAppState extends ConsumerState<SudaradApp> with WidgetsBindingObserver {
  AppLifecycleState? _lastState;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Gated on having actually passed through `paused`, not just any
  // transition to `resumed`: dragging down the notification shade (or an
  // app-switcher preview, an incoming call banner, etc.) only ever reaches
  // `inactive` — the app stays fully visible the whole time — and must not
  // force a fingerprint prompt for something that was never really leaving
  // the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cameFromBackground = _lastState == AppLifecycleState.paused;
    _lastState = state;
    if (state == AppLifecycleState.resumed && cameFromBackground) {
      ref.read(authProvider.notifier).lockIfNeeded();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(localeProvider);

    // Agent health reporting only makes sense for a MEDICAL_CENTER_ADMIN
    // account (technicianMode is just a UI toggle on that same account, not
    // a gate) — start/stop the foreground-only ping as auth state changes.
    ref.listen(authProvider, (previous, next) {
      final user = next.user;
      if (next.status == AuthStatus.authenticated &&
          user != null &&
          user.role == UserRole.medicalCenterAdmin &&
          user.medicalCenterId != null) {
        AgentHealthPingService.instance.start(user.medicalCenterId!);
      } else {
        AgentHealthPingService.instance.stop();
      }
    });

    return MaterialApp.router(
      title: 'Sudarad',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    );
  }
}
