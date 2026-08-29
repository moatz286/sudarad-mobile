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
/// (only relevant for a logged-in medical-center-admin account).
class SudaradApp extends ConsumerWidget {
  const SudaradApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
