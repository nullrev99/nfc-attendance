import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_attendance/core/constants/app_constants.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/core/database/database_provider.dart';
import 'package:nfc_attendance/core/router/app_router.dart';
import 'package:nfc_attendance/core/theme/app_theme.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/presentation/scanner_screen.dart';
import 'package:nfc_attendance/features/backup/data/json_backup_service.dart';
import 'package:nfc_attendance/features/backup/domain/backup_entity.dart';
import 'package:nfc_attendance/features/settings/presentation/settings_screen.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';
import 'package:nfc_attendance/features/users/presentation/user_form_screen.dart';

import '../../support/fake_nfc_platform.dart';
import '../../support/real_fonts.dart';

void main() {
  setUpAll(loadRealFonts);

  test('manual check-in works without an NFC card and logs audit', () async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final DriftUsersRepository users = DriftUsersRepository(db);
    final DriftAttendanceRepository att = DriftAttendanceRepository(db);
    final int profileId = (await db.select(db.profiles).getSingle()).id;

    final int userId = (await users.createUser(
      profileId: profileId,
      fullName: 'سارا حسینی',
      ageGroup: 'نوجوان',
      sport: 'فوتبال',
    )).valueOrNull!;

    final CheckInOutcome outcome = (await att.recordManualCheckIn(
      userId: userId,
      profileId: profileId,
      date: DateTime(2026, 11, 20, 17, 0),
    )).valueOrNull!;
    expect(outcome, isA<CheckInSuccess>());

    final List<AttendanceRecord> records = await db
        .select(db.attendanceRecords)
        .get();
    expect(records, hasLength(1));
    expect(records.single.cardId, isNull);
    expect(records.single.isManualEntry, isTrue);

    final List<AuditLogData> logs = await db.select(db.auditLog).get();
    expect(
      logs.any((AuditLogData l) => l.action == 'attendance.manual_add'),
      isTrue,
    );
  });

  test(
    'backup verify and restore succeed when NFC record cardId is nullified',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'backup_null_card_',
      );
      final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
      final DriftUsersRepository users = DriftUsersRepository(db);
      final DriftAttendanceRepository att = DriftAttendanceRepository(db);
      final int profileId = (await db.select(db.profiles).getSingle()).id;

      final int userId = (await users.createUser(
        profileId: profileId,
        fullName: 'امیرحسین رضایی',
        ageGroup: 'جوان',
        sport: 'فوتبال',
      )).valueOrNull!;
      await users.assignCard(userId: userId, rawUid: 'AA:BB:CC:DD');
      await att.checkInByCardUid(
        'AA:BB:CC:DD',
        profileId: profileId,
        now: DateTime(2026, 11, 20, 17, 0),
      );

      // Simulate ON DELETE SET NULL on nfc_cards deletion.
      await db.delete(db.nfcCards).go();
      final AttendanceRecord rec = await db
          .select(db.attendanceRecords)
          .getSingle();
      expect(rec.cardId, isNull);
      expect(rec.isManualEntry, isFalse);

      final JsonBackupService backup = JsonBackupService(
        dbProvider: () => db,
        documentsDirectoryProvider: () async => dir,
      );
      final BackupFileInfo file = (await backup.createBackup()).valueOrNull!;
      expect((await backup.verifyBackup(file.path)).valueOrNull, isTrue);
      expect((await backup.restoreBackup(file.path)).isSuccess, isTrue);
    },
  );

  test(
    'watchUsers sorts in Persian alphabet and normalizes Arabic characters',
    () async {
      final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftUsersRepository users = DriftUsersRepository(db);
      final int profileId = (await db.select(db.profiles).getSingle()).id;

      await users.createUser(
        profileId: profileId,
        fullName: 'گلاب مرادی',
        ageGroup: 'جوان',
        sport: 'فوتبال',
      );
      await users.createUser(
        profileId: profileId,
        fullName: 'پویا کریمی',
        ageGroup: 'جوان',
        sport: 'فوتبال',
      );
      await users.createUser(
        profileId: profileId,
        fullName: 'یاسر احمدی',
        ageGroup: 'جوان',
        sport: 'فوتبال',
      );

      final List<UserWithCards> all = await users
          .watchUsers(profileId: profileId)
          .first;
      expect(all.map((UserWithCards u) => u.user.fullName).toList(), <String>[
        'پویا کریمی',
        'گلاب مرادی',
        'یاسر احمدی',
      ]);

      // Searching with Arabic ي and ك finds Persian ی and ک.
      final List<UserWithCards> found = await users
          .watchUsers(profileId: profileId, query: 'كريمي')
          .first;
      expect(found.map((UserWithCards u) => u.user.fullName), <String>[
        'پویا کریمی',
      ]);
    },
  );

  testWidgets(
    'ScannerScreen restores NFC listener after pushing UserFormScreen',
    (WidgetTester tester) async {
      final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
      final FakeNfcPlatform platform = FakeNfcPlatform();
      final NfcManagerService nfc = NfcManagerService(platform: platform);

      final GoRouter router = GoRouter(
        initialLocation: '/scanner',
        routes: <RouteBase>[
          GoRoute(path: '/scanner', builder: (_, _) => const ScannerScreen()),
          GoRoute(
            path: AppRoutes.userNew,
            builder: (_, GoRouterState s) =>
                UserFormScreen(initialUid: s.uri.queryParameters['initialUid']),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            nfcServiceProvider.overrideWithValue(nfc),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            locale: const Locale('fa', 'IR'),
            supportedLocales: const <Locale>[Locale('fa', 'IR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(platform.open, isTrue);

      await tester.runAsync(() => platform.tap(<int>[0x11, 0x22, 0x33, 0x44]));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();

      expect(find.text('کاربر جدید'), findsOneWidget);
      await tester.tap(find.text('کاربر جدید'));
      await tester.pumpAndSettle();
      expect(find.byType(UserFormScreen), findsOneWidget);

      router.pop();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(platform.open, isTrue);

      tester.widgetList(find.byType(ProviderScope));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets('SettingsScreen displays developer name and Eitaa ID cleanly', (
    WidgetTester tester,
  ) async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('fa', 'IR'),
          supportedLocales: const <Locale>[Locale('fa', 'IR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.textContaining(AppConstants.developerEitaaId),
      300,
    );
    expect(find.textContaining(AppConstants.developerName), findsOneWidget);
    expect(find.textContaining(AppConstants.developerEitaaId), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.runAsync(() => db.close());
  });
}
