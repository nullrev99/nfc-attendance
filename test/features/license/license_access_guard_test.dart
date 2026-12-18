import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/router/app_router.dart';
import 'package:nfc_attendance/features/auth/domain/auth_state.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/presentation/dashboard_providers.dart';
import 'package:nfc_attendance/features/auth/presentation/auth_providers.dart';
import 'package:nfc_attendance/features/license/domain/license_models.dart';
import 'package:nfc_attendance/features/license/domain/license_repository.dart';
import 'package:nfc_attendance/features/license/presentation/license_providers.dart';
import 'package:nfc_attendance/features/settings/domain/app_settings_entity.dart';

class _TestAuthController extends AuthController {
  _TestAuthController(this.status);

  final AuthStatus status;

  @override
  AuthState build() => AuthState(status: status);
}

class _TestLicenseRepository extends Fake implements LicenseRepository {
  _TestLicenseRepository(this.status);

  final LicenseStatus status;

  @override
  Future<LicenseState> initialize({DateTime? now}) async {
    return LicenseState(status: status);
  }
}

Future<void> _pumpRouter(
  WidgetTester tester, {
  required AuthStatus authStatus,
  required LicenseStatus licenseStatus,
  String initialLocation = AppRoutes.dashboard,
}) async {
  // Unmount before the test ends so drift's stream-close timer can run.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authControllerProvider.overrideWith(
          () => _TestAuthController(authStatus),
        ),
        licenseRepositoryProvider.overrideWithValue(
          _TestLicenseRepository(licenseStatus),
        ),
        dashboardStatsProvider.overrideWith(
          (ref) => Stream<DashboardStats>.value(
            const DashboardStats(
              presentTodayCount: 5,
              totalActiveUsersCount: 20,
            ),
          ),
        ),
        appSettingsStreamProvider.overrideWith(
          (ref) => Stream<AppSettingsEntity>.value(AppSettingsEntity.defaults),
        ),
      ],
      child: Consumer(
        builder: (BuildContext context, WidgetRef ref, Widget? child) {
          return MaterialApp.router(routerConfig: ref.watch(appRouterProvider));
        },
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 700));
  final BuildContext context = tester.element(find.byType(MaterialApp));
  ProviderScope.containerOf(
    context,
  ).read(appRouterProvider).go(initialLocation);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('unlicensed user cannot access the dashboard', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.unlocked,
      licenseStatus: LicenseStatus.notActivated,
    );

    expect(find.text('فعال‌سازی آفلاین'), findsOneWidget);
    expect(find.text('ثبت ورود سریع'), findsNothing);
  });

  testWidgets('active license still requires PIN authentication', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.locked,
      licenseStatus: LicenseStatus.active,
    );

    expect(find.text('خوش آمدید'), findsOneWidget);
    expect(find.text('ثبت ورود سریع'), findsNothing);
  });

  testWidgets('active license and unlocked PIN allow the dashboard', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.unlocked,
      licenseStatus: LicenseStatus.active,
    );

    expect(find.text('ثبت ورود سریع'), findsOneWidget);
  });

  testWidgets('customer cannot open the owner panel', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.unlocked,
      licenseStatus: LicenseStatus.active,
      initialLocation: AppRoutes.ownerPanel,
    );

    expect(find.text('پنل لایسنس مدیر'), findsNothing);
    expect(find.text('ثبت ورود سریع'), findsOneWidget);
  });

  testWidgets('owner can open the owner panel', (WidgetTester tester) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.unlocked,
      licenseStatus: LicenseStatus.owner,
      initialLocation: AppRoutes.ownerPanel,
    );

    expect(find.text('پنل لایسنس مدیر'), findsOneWidget);
  });

  testWidgets('owner can access PIN recovery while locked', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.locked,
      licenseStatus: LicenseStatus.owner,
      initialLocation: AppRoutes.ownerPinRecovery,
    );

    expect(find.text('بازیابی رمز توسط مدیر'), findsOneWidget);
  });

  testWidgets('unlocked owner cannot remain on PIN recovery', (
    WidgetTester tester,
  ) async {
    await _pumpRouter(
      tester,
      authStatus: AuthStatus.unlocked,
      licenseStatus: LicenseStatus.owner,
      initialLocation: AppRoutes.ownerPinRecovery,
    );

    expect(find.text('بازیابی رمز توسط مدیر'), findsNothing);
    expect(find.text('ثبت ورود سریع'), findsOneWidget);
  });
}
