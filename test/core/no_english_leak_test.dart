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
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/attendance/presentation/attendance_history_screen.dart';
import 'package:nfc_attendance/features/attendance/presentation/dashboard_screen.dart';
import 'package:nfc_attendance/features/attendance/presentation/scanner_screen.dart';
import 'package:nfc_attendance/features/profiles/presentation/profiles_screen.dart';
import 'package:nfc_attendance/features/reports/presentation/reports_screen.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/presentation/audit_log_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/day_calendar_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/day_detail_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/schedule_settings_screen.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';
import 'package:nfc_attendance/features/users/presentation/user_detail_screen.dart';
import 'package:nfc_attendance/features/users/presentation/user_form_screen.dart';
import 'package:nfc_attendance/features/users/presentation/users_list_screen.dart';

import '../support/fake_nfc_platform.dart';
import '../support/real_fonts.dart';

/// §15: every visible string on the main screens is Persian. Western digits
/// and Latin words fail the test; the only Latin allowed are the technical
/// names the operator sees on the phone and files: NFC, JSON, xlsx, Excel.
final RegExp _latinWord = RegExp(r'[A-Za-z]+');
final RegExp _westernDigit = RegExp(r'[0-9]');
const Set<String> _allowed = <String>{'NFC', 'JSON', 'xlsx'};

void main() {
  late int userId;
  setUpAll(loadRealFonts);

  Future<AppDatabase> seeded(WidgetTester tester) async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.runAsync(() async {
      final int profileId = (await db.select(db.profiles).getSingle()).id;
      final DateTime now = DateTime.now();
      await DriftClassDayRepository(db).addScheduleVersion(
        profileId: profileId,
        effectiveFrom: DayKey.fromDateTime(now).addDays(-40),
        weekdays: WeekdaySet.of(<PersianWeekday>{
          PersianWeekday.saturday,
          PersianWeekday.monday,
          PersianWeekday.wednesday,
        }),
        expectedSessions: 13,
      );
      final DriftUsersRepository users = DriftUsersRepository(db);
      final DriftAttendanceRepository att = DriftAttendanceRepository(db);
      for (int i = 0; i < 4; i++) {
        final int id = (await users.createUser(
          profileId: profileId,
          fullName: 'عضو شماره ${'۱۲۳۴'[i]}',
          ageGroup: 'نوجوانان',
          sport: 'فوتبال',
        )).valueOrNull!;
        if (i == 0) userId = id;
        final String uid = '04A1B2C${i + 1}';
        await users.assignCard(userId: id, rawUid: uid);
        for (int d = 0; d < 20; d += 2) {
          await att.checkInByCardUid(
            uid,
            profileId: profileId,
            now: now.subtract(Duration(days: d)),
          );
        }
      }
    });
    return db;
  }

  final Map<String, Widget Function()> screens = <String, Widget Function()>{
    'dashboard': () => const DashboardScreen(),
    'scanner': () => const ScannerScreen(),
    'history': () => const AttendanceHistoryScreen(),
    'users': () => const UsersListScreen(),
    'user detail': () => UserDetailScreen(userId: userId),
    'user form': () => const UserFormScreen(),
    'profiles': () => const ProfilesScreen(),
    'reports': () => const ReportsScreen(),
    'calendar': () => const DayCalendarScreen(),
    'day detail': () =>
        DayDetailScreen(day: DayKey.fromDateTime(DateTime.now())),
    'schedule': () => const ScheduleSettingsScreen(),
    'audit log': () => const AuditLogScreen(),
  };

  for (final MapEntry<String, Widget Function()> s in screens.entries) {
    testWidgets('${s.key}: no English text or Western digits', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final AppDatabase db = await seeded(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            appDatabaseProvider.overrideWithValue(db),
            nfcServiceProvider.overrideWithValue(
              NfcManagerService(platform: FakeNfcPlatform()),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('fa', 'IR'),
            supportedLocales: const <Locale>[Locale('fa', 'IR')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: s.value(),
          ),
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      final List<String> bad = <String>[];
      int texts = 0;
      for (final RichText rt in tester.widgetList<RichText>(
        find.byType(RichText),
      )) {
        final String t = rt.text.toPlainText();
        if (t.trim().isEmpty) continue;
        // Icon glyphs are private-use characters, not text.
        if (t.runes.every((int r) => r >= 0xE000 && r <= 0xF8FF)) continue;
        texts++;
        final Iterable<String> words = _latinWord
            .allMatches(t)
            .map((Match m) => m.group(0)!)
            .where((String w) => !_allowed.contains(w));
        // Card UIDs are hexadecimal by nature (04:A1:B2:C1).
        final String noUid = t.replaceAll(
          RegExp(r'\b[0-9A-F]{2}(:[0-9A-F]{2}){3,9}\b'),
          '',
        );
        if (words.isNotEmpty && noUid.contains(_latinWord) ||
            _westernDigit.hasMatch(noUid)) {
          bad.add(t);
        }
      }
      expect(texts, greaterThan(3), reason: 'screen rendered text');
      expect(bad, isEmpty, reason: '${s.key} shows: $bad');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle(const Duration(milliseconds: 1));
      await tester.runAsync(() => db.close());
    });
  }
}
