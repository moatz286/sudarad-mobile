import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../theme/app_colors.dart';
import '../widgets/role_shell.dart';
import 'go_router_refresh_stream.dart';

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

import '../../features/technician/dashboard/technician_dashboard_screen.dart';
import '../../features/technician/direct_receive/direct_receive_screen.dart';
import '../../features/technician/agent_discovery/agent_discovery_screen.dart';
import '../../features/technician/usb_import/usb_import_screen.dart';
import '../../features/technician/link_request/link_request_screen.dart';
import '../../features/technician/upload_progress/upload_progress_screen.dart';

import '../../features/radiologist/dashboard/radiologist_dashboard_screen.dart';
import '../../features/radiologist/available_studies/available_studies_screen.dart';
import '../../features/radiologist/my_studies/my_studies_screen.dart';
import '../../features/radiologist/viewer/study_viewer_screen.dart';
import '../../features/radiologist/report/report_screen.dart';
import '../../features/radiologist/profile/radiologist_profile_screen.dart';
import '../../features/radiologist/teaching_library/teaching_library_screen.dart';
import '../../features/radiologist/bookmarks/bookmarks_screen.dart';
import '../../features/radiologist/earnings/earnings_screen.dart';

import '../../features/shared/notifications/notifications_screen.dart';
import '../../features/shared/profile/profile_screen.dart';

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

String _homeForRole(UserRole role, bool technicianMode) {
  switch (role) {
    case UserRole.medicalCenterAdmin:
      return technicianMode ? '/technician/dashboard' : '/center/dashboard';
    case UserRole.radiologist:
      return '/radiologist/dashboard';
    case UserRole.registrar:
    case UserRole.systemAdmin:
    case UserRole.accountant:
      return '/unsupported-role';
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.watch(authProvider.notifier);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: GoRouterRefreshStream(authNotifier.stream),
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

      // ---- Technician shell ----
      ShellRoute(
        builder: (context, state, child) => RoleShell(
          currentRoute: state.matchedLocation,
          destinations: _technicianDestinations,
          title: 'Sudarad Technician',
          extraActions: [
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
      GoRoute(
        path: '/radiologist/report/:studyId',
        builder: (context, state) => ReportScreen(studyId: state.pathParameters['studyId']!),
      ),
      GoRoute(path: '/radiologist/profile', builder: (context, state) => const RadiologistProfileScreen()),
      GoRoute(path: '/radiologist/earnings', builder: (context, state) => const EarningsScreen()),
    ],
  );
});

class _UnsupportedRoleScreen extends ConsumerWidget {
  const _UnsupportedRoleScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              const Text(
                'This account role is not supported in the mobile app.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
              ),
              const SizedBox(height: 8),
              const Text(
                'Please use the Sudarad web app instead.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => ref.read(authProvider.notifier).logout(),
                child: const Text('Logout'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
