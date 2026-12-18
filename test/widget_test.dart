import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/presentation/dashboard_providers.dart';
import 'package:nfc_attendance/features/auth/domain/auth_state.dart';
import 'package:nfc_attendance/features/auth/domain/auth_storage.dart';
import 'package:nfc_attendance/features/auth/presentation/auth_providers.dart';
import 'package:nfc_attendance/features/license/domain/license_models.dart';
import 'package:nfc_attendance/features/license/domain/license_repository.dart';
import 'package:nfc_attendance/features/license/presentation/license_providers.dart';
import 'package:nfc_attendance/features/profiles/domain/profile_entity.dart';
import 'package:nfc_attendance/features/profiles/presentation/profiles_providers.dart';
import 'package:nfc_attendance/features/settings/domain/app_settings_entity.dart';
import 'package:nfc_attendance/main.dart';

class _UnlockedAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.unlocked);
}

class _ActiveLicenseRepository extends Fake implements LicenseRepository {
  @override
  Future<LicenseState> initialize({DateTime? now}) async {
    return const LicenseState(status: LicenseStatus.active);
  }
}

class _FakeAuthStorage implements AuthStorage {
  @override
  Future<PinRecord?> readPinRecord() async =>
      PinRecord(hash: Uint8List(32), salt: Uint8List(16), iterations: 1);

  @override
  Future<void> writePinRecord(PinRecord record) async {}

  @override
  Future<LockoutRecord> readLockout() async => const LockoutRecord();

  @override
  Future<void> writeLockout({
    required int failedAttempts,
    DateTime? lockedUntil,
  }) async {}
}

void main() {
  testWidgets('renders dashboard with primary NFC CTA when unlocked', (
    WidgetTester tester,
  ) async {
    final ProfileEntity profile = ProfileEntity(
      id: 1,
      name: 'پروفایل اصلی',
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          authStorageProvider.overrideWithValue(_FakeAuthStorage()),
          authControllerProvider.overrideWith(_UnlockedAuthController.new),
          licenseRepositoryProvider.overrideWithValue(
            _ActiveLicenseRepository(),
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
            (ref) =>
                Stream<AppSettingsEntity>.value(AppSettingsEntity.defaults),
          ),
          profilesProvider.overrideWith(
            (ref) =>
                Stream<List<ProfileEntity>>.value(<ProfileEntity>[profile]),
          ),
          activeProfileProvider.overrideWith(
            (ref) => Stream<ProfileEntity?>.value(profile),
          ),
        ],
        child: const NfcAttendanceApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('ثبت ورود سریع'), findsOneWidget);
    expect(find.text('داشبورد'), findsOneWidget);
    expect(find.text('حاضرین امروز'), findsOneWidget);
    expect(find.text('کل کاربران فعال'), findsOneWidget);
  });
}
