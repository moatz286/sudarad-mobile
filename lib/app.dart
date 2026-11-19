import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/models/user.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/locale_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/agent_health_ping_service.dart';
import 'core/services/app_update_service.dart';
import 'core/services/local_notification_service.dart';
import 'core/services/push_notification_service.dart';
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
    // Fire-and-forget: no-op on a sideloaded build or off Android, and a
    // failed check has nothing worth surfacing on a cold start (the About
    // screen's manual "Check for Updates" gives real feedback on request).
    unawaited(AppUpdateService.instance.silentCheck());
    _wireNotificationTaps();
  }

  // Tapping a push (background or cold start) or a foreground local
  // notification opens its destination — e.g. a consultation chat. Auth is
  // handled by the router's redirect, which parks the target until sign-in.
  void _wireNotificationTaps() {
    void open(String route, {bool coldStart = false}) {
      final router = ref.read(routerProvider);
      coldStart ? router.go(route) : router.push(route);
    }

    LocalNotificationService.instance.onTapPayload = (route) => open(route);
    unawaited(PushNotificationService.instance
        .attachTapHandlers((route, {required coldStart}) => open(route, coldStart: coldStart)));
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
      unawaited(_completeUpdateIfReady());
    }
  }

  // A flexible update kicked off by silentCheck() can finish downloading
  // while the app is backgrounded — catches that on resume and prompts to
  // install via Play's own UI (completeFlexibleUpdate() itself shows it;
  // no BuildContext/Scaffold needed here). Not called on cold start:
  // silentCheck()'s own initial checkForUpdate() call already covers that
  // case (installStatus == downloaded is possible there too, but starting
  // *another* flexible update session on top of an already-downloaded one
  // is harmless — Play Core just reports updateNotAvailable — so no
  // special-casing needed in silentCheck() itself).
  Future<void> _completeUpdateIfReady() async {
    if (await AppUpdateService.instance.hasUpdateReadyToInstall()) {
      await AppUpdateService.instance.completeFlexibleUpdate();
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
