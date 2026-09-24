import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/role_shell.dart';
import 'go_router_refresh_stream.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../features/auth/splash_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/forgot_password_screen.dart';

import '../../features/center/dashboard/center_dashboard_screen.dart';
import '../../features/center/study_requests/study_request_list_screen.dart';
import '../../features/center/study_requests/create_study_request_screen.dart';
import '../../features/center/study_requests/study_request_detail_screen.dart';
import '../../features/center/studies/center_studies_screen.dart';
import '../../features/center/studies/study_detail_screen.dart';
import '../../features/center/radiologists/center_radiologists_screen.dart';
import '../../features/center/settings/center_settings_screen.dart';
import '../../features/center/pricing/center_pricing_screen.dart';

import '../../features/technician/dashboard/technician_dashboard_screen.dart';
import '../../features/technician/direct_receive/direct_receive_screen.dart';
import '../../features/technician/agent_discovery/agent_discovery_screen.dart';
import '../../features/technician/usb_import/usb_import_screen.dart';
import '../../features/technician/device_upload/device_upload_screen.dart';
import '../../features/technician/link_request/link_request_screen.dart';
import '../../features/technician/upload_progress/upload_progress_screen.dart';

import '../../features/radiologist/dashboard/radiologist_dashboard_screen.dart';
import '../../features/radiologist/available_studies/available_studies_screen.dart';
import '../../features/radiologist/my_studies/my_studies_screen.dart';
import '../../features/radiologist/viewer/study_viewer_screen.dart';
import '../../features/radiologist/report/report_screen.dart';
import '../../features/radiologist/teaching_library/teaching_library_screen.dart';
import '../../features/radiologist/teaching_library/post_detail_screen.dart';
import '../../features/radiologist/teaching_library/mind_map_viewer_screen.dart';
import '../../features/radiologist/teaching_library/quiz_session_screen.dart';
import '../../features/radiologist/second_opinion/second_opinion_list_screen.dart';
import '../../features/radiologist/second_opinion/second_opinion_detail_screen.dart';
import '../api/second_opinion_api.dart';
import '../../features/radiologist/collaboration/collaboration_inbox_screen.dart';
import '../../features/radiologist/collaboration/collaboration_chat_screen.dart';
import '../../features/radiologist/collaboration/new_consultation_screen.dart';
import '../api/collaboration_api.dart';
import '../../features/radiologist/doctor_consult/doctor_consult_inbox_screen.dart';
import '../../features/radiologist/doctor_consult/doctor_consult_session_screen.dart';
import '../api/teaching_library_api.dart';
import '../../features/radiologist/bookmarks/bookmarks_screen.dart';
import '../../features/radiologist/earnings/earnings_screen.dart';

import '../../features/shared/notifications/notifications_screen.dart';
import '../../features/shared/profile/profile_screen.dart';
import '../../features/shared/support/my_tickets_screen.dart';
import '../../features/shared/support/create_ticket_screen.dart';
import '../../features/shared/support/ticket_detail_screen.dart';
import '../../features/shared/support/help_center_screen.dart';
import '../../features/shared/support/article_detail_screen.dart';

import '../../features/radiologist/teaching_panel/teaching_panel_screen.dart';
import '../../features/radiologist/reports/radiologist_reports_screen.dart';
import '../../features/center/reports/center_reports_screen.dart';
import '../../features/center/second_opinion/center_second_opinion_list_screen.dart';
import '../../features/center/second_opinion/center_second_opinion_detail_screen.dart';
import '../../features/shared/reports/report_detail_screen.dart';
import '../../features/registrar/dashboard/registrar_dashboard_screen.dart';
import '../../features/registrar/cases/registrar_cases_screen.dart';
import '../../features/registrar/cases/registrar_case_detail_screen.dart';
import '../../features/registrar/reports/registrar_reports_screen.dart';

const _centerDestinations = [
  ShellDestination(route: '/center/dashboard', icon: Icons.dashboard_rounded, label: 'Dashboard'),
  ShellDestination(route: '/center/study-requests', icon: Icons.assignment_rounded, label: 'Requests'),
  ShellDestination(route: '/center/studies', icon: Icons.folder_copy_rounded, label: 'Studies'),
  ShellDestination(route: '/center/radiologists', icon: Icons.people_rounded, label: 'Radiologists'),
  ShellDestination(route: '/center/settings', icon: Icons.settings_rounded, label: 'Settings'),
];

const _technicianDestinations = [
  ShellDestination(route: '/technician/dashboard', icon: Icons.dashboard_rounded, label: 'Dashboard'),
  ShellDestination(route: '/technician/direct-receive', icon: Icons.cable_rounded, label: 'Direct'),
  ShellDestination(route: '/technician/agent-discovery', icon: Icons.router_rounded, label: 'Agent'),
  ShellDestination(route: '/technician/usb-import', icon: Icons.usb_rounded, label: 'USB'),
];

const _radiologistDestinations = [
  ShellDestination(route: '/radiologist/dashboard', icon: Icons.dashboard_rounded, label: 'Dashboard'),
  ShellDestination(route: '/radiologist/available', icon: Icons.search_rounded, label: 'Available'),
  ShellDestination(route: '/radiologist/my-studies', icon: Icons.assignment_rounded, label: 'My Studies'),
  ShellDestination(route: '/radiologist/teaching-library', icon: Icons.school_rounded, label: 'Teaching'),
  ShellDestination(route: '/radiologist/bookmarks', icon: Icons.bookmark_rounded, label: 'Bookmarks'),
];

const _registrarDestinations = [
  ShellDestination(route: '/registrar/dashboard', icon: Icons.dashboard_rounded, label: 'Dashboard'),
  ShellDestination(route: '/registrar/cases', icon: Icons.assignment_rounded, label: 'My Cases'),
  ShellDestination(route: '/registrar/reports', icon: Icons.description_rounded, label: 'Reports'),
  ShellDestination(route: '/registrar/library', icon: Icons.school_rounded, label: 'Teaching'),
];

/// Picks the landing route for a freshly-authenticated user based on role.
/// A medical-center-admin's home flips between the center dashboard and the
/// technician dashboard depending on the local `technicianMode` toggle;
/// roles the mobile app doesn't support at all are routed to a dead-end
/// screen telling them to use the web app.
String _homeForRole(UserRole role, bool technicianMode) {
  switch (role) {
    case UserRole.medicalCenterAdmin:
      return technicianMode ? '/technician/dashboard' : '/center/dashboard';
    case UserRole.radiologist:
      return '/radiologist/dashboard';
    case UserRole.registrar:
      return '/registrar/dashboard';
    case UserRole.systemAdmin:
    case UserRole.accountant:
    case UserRole.supportAgent:
      return '/unsupported-role';
  }
}

/// The app's single [GoRouter], covering every role's screens as one route
/// table gated by [AuthState]. Rebuilt (via [GoRouterRefreshStream]) on
/// every auth state change so login/logout immediately re-evaluates
/// [redirect] rather than waiting for the next navigation.
final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.watch(authProvider.notifier);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(authNotifier.stream),
    // Central auth guard: unknown auth state pins the user on /splash,
    // unauthenticated forces /login (except the auth routes themselves),
    // and an authenticated user landing on /splash or an auth route gets
    // bounced to their role's home. Every other route is left alone.
    redirect: (context, state) {
      final authState = ref.read(authProvider);
      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/login' || loc == '/forgot-password';

      if (authState.status == AuthStatus.unknown) {
        return loc == '/splash' ? null : '/splash';
      }
      if (authState.status == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : '/login';
      }
      // Locked shares the login route with unauthenticated — LoginScreen
      // itself renders the fingerprint prompt instead of the form when a
      // dormant session exists (see AuthStatus.locked handling there), so
      // there's no separate route to bounce to.
      if (authState.status == AuthStatus.locked) {
        return loc == '/login' ? null : '/login';
      }
      // authenticated
      if (loc == '/splash' || isAuthRoute) {
        return _homeForRole(authState.user!.role, authState.technicianMode);
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/forgot-password', builder: (context, state) => const ForgotPasswordScreen()),
      GoRoute(
        path: '/unsupported-role',
        builder: (context, state) => const _UnsupportedRoleScreen(),
      ),
      GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
      GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
      GoRoute(path: '/support/tickets', builder: (context, state) => const MyTicketsScreen()),
      GoRoute(
        path: '/support/tickets/:id',
        builder: (context, state) => TicketDetailScreen(ticketId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/support/new', builder: (context, state) => const CreateTicketScreen()),
      GoRoute(path: '/support/help', builder: (context, state) => const HelpCenterScreen()),
      GoRoute(
        path: '/support/help/:slug',
        builder: (context, state) => ArticleDetailScreen(slug: state.pathParameters['slug']!),
      ),

      // ---- Center Admin shell ----
      ShellRoute(
        builder: (context, state, child) => RoleShell(
          currentRoute: state.matchedLocation,
          destinations: _centerDestinations,
          title: 'Sudarad Center',
          child: child,
        ),
        routes: [
          GoRoute(path: '/center/dashboard', builder: (context, state) => const CenterDashboardScreen()),
          GoRoute(path: '/center/study-requests', builder: (context, state) => const StudyRequestListScreen()),
          GoRoute(path: '/center/studies', builder: (context, state) => const CenterStudiesScreen()),
          GoRoute(path: '/center/radiologists', builder: (context, state) => const CenterRadiologistsScreen()),
          GoRoute(path: '/center/settings', builder: (context, state) => const CenterSettingsScreen()),
        ],
      ),
      GoRoute(
        path: '/center/study-requests/new',
        builder: (context, state) => const CreateStudyRequestScreen(),
      ),
      GoRoute(
        path: '/center/study-requests/:id',
        builder: (context, state) => StudyRequestDetailScreen(requestId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/center/studies/:id',
        builder: (context, state) => StudyDetailScreen(studyId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/center/viewer/:studyId',
        builder: (context, state) => StudyViewerScreen(
          studyId: state.pathParameters['studyId']!,
          showReportAction: false,
        ),
      ),
      GoRoute(
        path: '/center/pricing',
        builder: (context, state) => const CenterPricingScreen(),
      ),

      // ---- Technician shell ----
      ShellRoute(
        builder: (context, state, child) => RoleShell(
          currentRoute: state.matchedLocation,
          destinations: _technicianDestinations,
          title: 'Sudarad Technician',
          extraActions: [
            Consumer(
              builder: (context, ref, _) => IconButton(
                tooltip: 'Switch to Center mode',
                icon: const Icon(Icons.swap_horiz_rounded),
                onPressed: () async {
                  await ref.read(authProvider.notifier).setTechnicianMode(false);
                  if (context.mounted) context.go('/center/dashboard');
                },
              ),
            ),
            IconButton(
              icon: const Icon(Icons.cloud_upload_outlined),
              onPressed: () => GoRouter.of(context).push('/technician/upload-progress'),
            ),
          ],
          child: child,
        ),
        routes: [
          GoRoute(path: '/technician/dashboard', builder: (context, state) => const TechnicianDashboardScreen()),
          GoRoute(path: '/technician/direct-receive', builder: (context, state) => const DirectReceiveScreen()),
          GoRoute(path: '/technician/agent-discovery', builder: (context, state) => const AgentDiscoveryScreen()),
          GoRoute(path: '/technician/usb-import', builder: (context, state) => const UsbImportScreen()),
        ],
      ),
      GoRoute(path: '/technician/link-request', builder: (context, state) => const LinkRequestScreen()),
      GoRoute(path: '/technician/upload-progress', builder: (context, state) => const UploadProgressScreen()),
      GoRoute(path: '/technician/device-upload', builder: (context, state) => const DeviceUploadScreen()),

      // ---- Radiologist shell ----
      ShellRoute(
        builder: (context, state, child) => RoleShell(
          currentRoute: state.matchedLocation,
          destinations: _radiologistDestinations,
          title: 'Sudarad Radiologist',
          child: child,
        ),
        routes: [
          GoRoute(path: '/radiologist/dashboard', builder: (context, state) => const RadiologistDashboardScreen()),
          GoRoute(path: '/radiologist/available', builder: (context, state) => const AvailableStudiesScreen()),
          GoRoute(path: '/radiologist/my-studies', builder: (context, state) => const MyStudiesScreen()),
          GoRoute(path: '/radiologist/teaching-library', builder: (context, state) => const TeachingLibraryScreen()),
          GoRoute(path: '/radiologist/bookmarks', builder: (context, state) => const BookmarksScreen()),
        ],
      ),
      GoRoute(
        path: '/radiologist/viewer/:studyId',
        builder: (context, state) => StudyViewerScreen(studyId: state.pathParameters['studyId']!),
      ),
      // Second-opinion review is a separate flow from the primary report
      // (its own submit-opinion sheet, not ReportScreen) — showReportAction
      // false keeps the "write report" shortcut from pointing a second
      // opinion reviewer at the wrong (primary) report screen.
      GoRoute(
        path: '/second-opinion/viewer/:studyId',
        builder: (context, state) => StudyViewerScreen(
          studyId: state.pathParameters['studyId']!,
          showReportAction: false,
        ),
      ),
      GoRoute(
        path: '/radiologist/report/:studyId',
        builder: (context, state) => ReportScreen(studyId: state.pathParameters['studyId']!),
      ),
      // Opens a shared teaching case's images — the caller may not have
      // claimed or read this study themselves, so (like the second-opinion
      // and center/registrar viewer routes) this is read-only.
      GoRoute(
        path: '/radiologist/teaching-library/viewer/:studyId',
        builder: (context, state) => StudyViewerScreen(
          studyId: state.pathParameters['studyId']!,
          showReportAction: false,
        ),
      ),
      GoRoute(
        path: '/radiologist/teaching-library/post',
        builder: (context, state) => PostDetailScreen(post: state.extra as LibraryPost),
      ),
      GoRoute(
        path: '/radiologist/teaching-library/mindmap',
        builder: (context, state) {
          final mindMap = state.extra as LibraryMindMap;
          return MindMapViewerScreen(title: mindMap.title, root: mindMap.rootNode);
        },
      ),
      GoRoute(
        path: '/radiologist/teaching-library/quiz',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return QuizSessionScreen(
            category: extra['category'] as String,
            questions: extra['questions'] as List<LibraryQuestion>,
          );
        },
      ),
      GoRoute(
        path: '/radiologist/second-opinions',
        builder: (context, state) => const SecondOpinionListScreen(),
      ),
      GoRoute(
        path: '/radiologist/second-opinions/:id',
        builder: (context, state) =>
            SecondOpinionDetailScreen(item: state.extra as SecondOpinion),
      ),
      GoRoute(
        path: '/radiologist/collaboration',
        builder: (context, state) => const CollaborationInboxScreen(),
      ),
      GoRoute(
        path: '/radiologist/collaboration/new',
        builder: (context, state) => const NewConsultationScreen(),
      ),
      GoRoute(
        path: '/radiologist/collaboration/:id',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return CollaborationChatScreen(
            consultation: extra['consultation'] as Consultation,
            myRadiologistId: extra['myRadiologistId'] as String,
          );
        },
      ),
      GoRoute(
        path: '/radiologist/doctor-consult',
        builder: (context, state) => const DoctorConsultInboxScreen(),
      ),
      GoRoute(
        path: '/radiologist/doctor-consult/:id',
        builder: (context, state) =>
            DoctorConsultSessionScreen(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/radiologist/earnings', builder: (context, state) => const EarningsScreen()),
      GoRoute(
        path: '/radiologist/teaching-panel',
        builder: (context, state) => const TeachingPanelScreen(),
      ),
      GoRoute(
        path: '/radiologist/reports',
        builder: (context, state) => const RadiologistReportsScreen(),
      ),
      GoRoute(
        path: '/radiologist/reports/:id',
        builder: (context, state) => ReportDetailScreen(reportId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/center/reports',
        builder: (context, state) => const CenterReportsScreen(),
      ),
      GoRoute(
        path: '/center/reports/:id',
        builder: (context, state) => ReportDetailScreen(reportId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/center/second-opinions',
        builder: (context, state) => const CenterSecondOpinionListScreen(),
      ),
      GoRoute(
        path: '/center/second-opinions/:id',
        builder: (context, state) =>
            CenterSecondOpinionDetailScreen(item: state.extra as SecondOpinion),
      ),
      ShellRoute(
        builder: (context, state, child) => RoleShell(
          currentRoute: state.matchedLocation,
          destinations: _registrarDestinations,
          title: 'Sudarad Registrar',
          child: child,
        ),
        routes: [
          GoRoute(path: '/registrar/dashboard', builder: (context, state) => const RegistrarDashboardScreen()),
          GoRoute(path: '/registrar/cases', builder: (context, state) => const RegistrarCasesScreen()),
          GoRoute(path: '/registrar/reports', builder: (context, state) => const RegistrarReportsScreen()),
          GoRoute(path: '/registrar/library', builder: (context, state) => const TeachingLibraryScreen()),
        ],
      ),
      GoRoute(
        path: '/registrar/cases/:studyId',
        builder: (context, state) =>
            RegistrarCaseDetailScreen(studyId: state.pathParameters['studyId']!),
      ),
      GoRoute(
        path: '/registrar/viewer/:studyId',
        builder: (context, state) => StudyViewerScreen(
          studyId: state.pathParameters['studyId']!,
          showReportAction: false,
        ),
      ),
    ],
  );
});

/// Dead-end shown to a logged-in user whose role isn't supported by the
/// mobile app (system admin, accountant) — only offers logout.
class _UnsupportedRoleScreen extends ConsumerWidget {
  const _UnsupportedRoleScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block_rounded, color: AppColors.danger, size: 48),
              const SizedBox(height: 16),
              Text(
                l10n.unsupportedRole_message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textPrimary, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.unsupportedRole_useWebApp,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => ref.read(authProvider.notifier).logout(),
                child: Text(l10n.common_logout),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
