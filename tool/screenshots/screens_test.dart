// Renders the main screens in the white theme to PNG for visual review.
// Run: flutter test tool/screenshots/screens_test.dart --update-goldens

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/database/database_provider.dart';
import 'package:nfc_attendance/core/theme/app_theme.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/presentation/dashboard_screen.dart';
import 'package:nfc_attendance/features/attendance/presentation/scanner_screen.dart';
import 'package:nfc_attendance/features/reports/presentation/reports_screen.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/presentation/users_list_screen.dart';

import '../../test/support/fake_nfc_platform.dart';
import '../../test/support/real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  Future<AppDatabase> seeded(WidgetTester tester) async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.runAsync(() async {
      final int profileId = (await db.select(db.profiles).getSingle()).id;
      final DriftUsersRepository users = DriftUsersRepository(db);
      final DriftAttendanceRepository att = DriftAttendanceRepository(db);
      const List<String> names = <String>[
        'علی رضایی',
        'سارا محمدی',
        'مهدی کریمی',
        'نگار احمدی',
        'رضا حسینی',
        'مریم موسوی',
        'امیر جعفری',
        'زهرا صادقی',
      ];
      for (int i = 0; i < names.length; i++) {
        final int id = (await users.createUser(
          profileId: profileId,
          fullName: names[i],
          ageGroup: i.isEven ? 'زیر ۱۲ سال' : 'نوجوانان',
          sport: 'فوتبال',
        )).valueOrNull!;
        final String uid =
            '04A1B2${(0x10 + i).toRadixString(16).toUpperCase()}';
        await users.assignCard(userId: id, rawUid: uid);
        if (i < 5) {
          await att.checkInByCardUid(
            uid,
            profileId: profileId,
            now: DateTime.now(),
          );
        }
      }
    });
    return db;
  }

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget screen, {
    required AppDatabase db,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          nfcServiceProvider.overrideWithValue(
            NfcManagerService(platform: FakeNfcPlatform()),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          locale: const Locale('fa', 'IR'),
          supportedLocales: const <Locale>[Locale('fa', 'IR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: screen,
        ),
      ),
    );
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../docs/screens/$name.png'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(() => db.close());
  }

  testWidgets(
    'dashboard',
    (WidgetTester t) async =>
        shoot(t, '1_dashboard', const DashboardScreen(), db: await seeded(t)),
  );
  testWidgets(
    'scanner',
    (WidgetTester t) async =>
        shoot(t, '2_scanner', const ScannerScreen(), db: await seeded(t)),
  );
  testWidgets(
    'users',
    (WidgetTester t) async =>
        shoot(t, '3_users', const UsersListScreen(), db: await seeded(t)),
  );
  testWidgets(
    'reports',
    (WidgetTester t) async =>
        shoot(t, '4_reports', const ReportsScreen(), db: await seeded(t)),
  );
}
