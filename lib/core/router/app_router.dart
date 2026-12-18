import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/attendance/presentation/attendance_history_screen.dart';
import '../../features/attendance/presentation/dashboard_screen.dart';
import '../../features/attendance/presentation/scanner_screen.dart';
import '../../features/auth/domain/auth_state.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../features/auth/presentation/change_pin_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/setup_pin_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/backup/presentation/backup_screen.dart';
import '../../features/license/domain/license_models.dart';
import '../../features/license/presentation/license_activation_screen.dart';
import '../../features/license/presentation/license_owner_panel_screen.dart';
import '../../features/license/presentation/license_owner_unlock_screen.dart';
import '../../features/license/presentation/license_providers.dart';
import '../../features/profiles/presentation/profiles_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/attendance/domain/rules/day_key.dart';
import '../../features/schedule/presentation/audit_log_screen.dart';
import '../../features/schedule/presentation/day_calendar_screen.dart';
import '../../features/schedule/presentation/day_detail_screen.dart';
import '../../features/schedule/presentation/schedule_settings_screen.dart';
import '../../features/schedule/presentation/today_class_card.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/users/presentation/user_detail_screen.dart';
import '../../features/users/presentation/user_form_screen.dart';
import '../../features/users/presentation/users_list_screen.dart';
import '../../shared/widgets/app_scaffold_shell.dart';
import 'navigator_keys.dart';

/// Named route paths used across the application.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String setupPin = '/setup-pin';
  static const String changePin = '/change-pin';
  static const String licenseActivation = '/license-activation';
  static const String ownerUnlock = '/owner-unlock';
  static const String ownerPinRecovery = '/owner-pin-recovery';
  static const String ownerPanel = '/owner-panel';

  static const String dashboard = '/dashboard';
  static const String users = '/users';
  static const String userNew = '/users/new';
  static const String reports = '/reports';
  static const String scanner = '/scanner';
  static const String attendanceHistory = '/attendance-history';
  static const String settings = '/settings';
  static const String profiles = '/profiles';
  static const String backup = '/backup';

  static String userDetail(int id) => '/users/$id';
  static String userEdit(int id) => '/users/$id/edit';
}

/// Bridges Riverpod auth changes to `GoRouter.refreshListenable`.
final class _AuthRefreshNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Decides where the user must be, based on license and PIN state.
String? _accessRedirect(
  AuthStatus authStatus,
  LicenseStatus licenseStatus,
  String location,
) {
  const Set<String> licenseGatePaths = <String>{
    AppRoutes.licenseActivation,
    AppRoutes.ownerUnlock,
  };
  const Set<String> authGatePaths = <String>{
    AppRoutes.splash,
    AppRoutes.login,
    AppRoutes.setupPin,
    AppRoutes.ownerPinRecovery,
    ...licenseGatePaths,
  };

  if (licenseStatus == LicenseStatus.checking) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }
  if (licenseStatus != LicenseStatus.active &&
      licenseStatus != LicenseStatus.owner) {
    return licenseGatePaths.contains(location)
        ? null
        : AppRoutes.licenseActivation;
  }

  switch (authStatus) {
    case AuthStatus.loading:
      return location == AppRoutes.splash ? null : AppRoutes.splash;
    case AuthStatus.needsSetup:
      return location == AppRoutes.setupPin ? null : AppRoutes.setupPin;
    case AuthStatus.locked:
      if (licenseStatus == LicenseStatus.owner &&
          location == AppRoutes.ownerPinRecovery) {
        return null;
      }
      return location == AppRoutes.login ? null : AppRoutes.login;
    case AuthStatus.unlocked:
      if (authGatePaths.contains(location)) return AppRoutes.dashboard;
      if (location == AppRoutes.ownerPanel &&
          licenseStatus != LicenseStatus.owner) {
        return AppRoutes.dashboard;
      }
      return null;
  }
}

/// Central `go_router` configuration provided via Riverpod.
final Provider<GoRouter> appRouterProvider = Provider<GoRouter>((ref) {
  final _AuthRefreshNotifier refresh = _AuthRefreshNotifier();
  ref.onDispose(refresh.dispose);
  ref.listen<AuthStatus>(
    authControllerProvider.select((AuthState s) => s.status),
    (AuthStatus? previous, AuthStatus next) => refresh.ping(),
  );
  ref.listen<LicenseStatus>(
    licenseControllerProvider.select((LicenseState s) => s.status),
    (LicenseStatus? previous, LicenseStatus next) => refresh.ping(),
  );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.dashboard,
    refreshListenable: refresh,
    redirect: (BuildContext context, GoRouterState state) {
      final AuthStatus authStatus = ref.read(authControllerProvider).status;
      final LicenseStatus licenseStatus = ref
          .read(licenseControllerProvider)
          .status;
      return _accessRedirect(authStatus, licenseStatus, state.matchedLocation);
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splash,
        builder: (BuildContext context, GoRouterState state) =>
            const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (BuildContext context, GoRouterState state) =>
            const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.setupPin,
        builder: (BuildContext context, GoRouterState state) =>
            const SetupPinScreen(),
      ),
      GoRoute(
        path: AppRoutes.licenseActivation,
        builder: (BuildContext context, GoRouterState state) =>
            const LicenseActivationScreen(),
      ),
      GoRoute(
        path: AppRoutes.ownerUnlock,
        builder: (BuildContext context, GoRouterState state) =>
            const LicenseOwnerUnlockScreen(),
      ),
      GoRoute(
        path: AppRoutes.ownerPinRecovery,
        builder: (BuildContext context, GoRouterState state) =>
            const SetupPinScreen(isRecovery: true),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.changePin,
        builder: (BuildContext context, GoRouterState state) =>
            const ChangePinScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell navigationShell,
            ) {
              return AppScaffoldShell(navigationShell: navigationShell);
            },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.dashboard,
                builder: (BuildContext context, GoRouterState state) =>
                    const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.users,
                builder: (BuildContext context, GoRouterState state) =>
                    const UsersListScreen(),
                routes: <RouteBase>[
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: 'new',
                    builder: (BuildContext context, GoRouterState state) =>
                        UserFormScreen(
                          initialUid: state.uri.queryParameters['initialUid'],
                        ),
                  ),
                  GoRoute(
                    parentNavigatorKey: rootNavigatorKey,
                    path: ':id',
                    builder: (BuildContext context, GoRouterState state) {
                      final int id = int.parse(state.pathParameters['id']!);
                      return UserDetailScreen(userId: id);
                    },
                    routes: <RouteBase>[
                      GoRoute(
                        parentNavigatorKey: rootNavigatorKey,
                        path: 'edit',
                        builder: (BuildContext context, GoRouterState state) {
                          final int id = int.parse(state.pathParameters['id']!);
                          return UserFormScreen(userId: id);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: AppRoutes.reports,
                builder: (BuildContext context, GoRouterState state) =>
                    const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.scanner,
        builder: (BuildContext context, GoRouterState state) {
          final String? mode = state.uri.queryParameters['mode'];
          return ScannerScreen(
            mode: mode == 'readUid' ? ScannerMode.readUid : ScannerMode.checkIn,
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.attendanceHistory,
        builder: (BuildContext context, GoRouterState state) =>
            const AttendanceHistoryScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.ownerPanel,
        builder: (BuildContext context, GoRouterState state) =>
            const LicenseOwnerPanelScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.settings,
        builder: (BuildContext context, GoRouterState state) =>
            const SettingsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.profiles,
        builder: (BuildContext context, GoRouterState state) =>
            const ProfilesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ScheduleRoutes.schedule,
        builder: (BuildContext context, GoRouterState state) =>
            const ScheduleSettingsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ScheduleRoutes.days,
        builder: (BuildContext context, GoRouterState state) =>
            const DayCalendarScreen(),
        routes: <RouteBase>[
          GoRoute(
            parentNavigatorKey: rootNavigatorKey,
            path: ':day',
            builder: (BuildContext context, GoRouterState state) {
              final DayKey? day = DayKey.tryParse(
                state.pathParameters['day'] ?? '',
              );
              return day == null
                  ? const DayCalendarScreen()
                  : DayDetailScreen(day: day);
            },
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: ScheduleRoutes.auditLog,
        builder: (BuildContext context, GoRouterState state) =>
            const AuditLogScreen(),
      ),
      GoRoute(
        parentNavigatorKey: rootNavigatorKey,
        path: AppRoutes.backup,
        builder: (BuildContext context, GoRouterState state) =>
            const BackupScreen(),
      ),
    ],
  );
});
