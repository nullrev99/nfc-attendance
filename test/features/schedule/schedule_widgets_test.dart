import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart'
    as rules;
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/schedule/data/drift_class_day_repository.dart';
import 'package:nfc_attendance/features/schedule/presentation/audit_log_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/day_detail_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/schedule_providers.dart';
import 'package:nfc_attendance/features/schedule/presentation/schedule_settings_screen.dart';
import 'package:nfc_attendance/features/schedule/presentation/today_class_card.dart';

/// 1405/08/13 (Wednesday), 18:00.
final DateTime kNow = DateTime(2026, 11, 4, 18);
final DayKey kToday = DayKey.fromDateTime(kNow);
DayKey j(int d) => DayKey.fromJalali(1405, 8, d);

final class _Env {
  _Env(this.db, this.repo, this.profileId);
  final AppDatabase db;
  final DriftClassDayRepository repo;
  final int profileId;
}

Future<_Env> _env(WidgetTester tester) async {
  late _Env env;
  await tester.runAsync(() async {
    final AppDatabase db = AppDatabase.forTesting(NativeDatabase.memory());
    final int profileId = (await db.select(db.profiles).getSingle()).id;
    env = _Env(db, DriftClassDayRepository(db, clock: () => kNow), profileId);
  });
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(env.db.close);
  });
  return env;
}

Future<int> _member(_Env e, String name) async {
  final int id = await e.db
      .into(e.db.users)
      .insert(
        UsersCompanion.insert(
          profileId: e.profileId,
          fullName: name,
          ageGroup: 'زیر ۱۲ سال',
          sport: 'فوتبال',
        ),
      );
  await e.db
      .into(e.db.membershipPeriods)
      .insert(
        MembershipPeriodsCompanion.insert(
          userId: id,
          profileId: e.profileId,
          startDay: j(1).key,
        ),
      );
  return id;
}

Future<void> _schedule(_Env e) => e.repo.addScheduleVersion(
  profileId: e.profileId,
  effectiveFrom: j(1),
  weekdays: WeekdaySet.of(<PersianWeekday>[
    PersianWeekday.saturday,
    PersianWeekday.monday,
    PersianWeekday.wednesday,
  ]),
  expectedSessions: 13,
);

Future<void> _pump(WidgetTester tester, _Env e, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        classDayRepositoryProvider.overrideWithValue(e.repo),
        activeProfileIdProvider.overrideWithValue(e.profileId),
        todayProvider.overrideWith((ref) => Stream<DayKey>.value(kToday)),
        clockProvider.overrideWithValue(() => kNow),
      ],
      child: MaterialApp(
        locale: const Locale('fa', 'IR'),
        supportedLocales: const <Locale>[Locale('fa', 'IR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: child,
      ),
    ),
  );
  await _settle(tester);
}

/// Lets Drift's isolate-free streams deliver, then pumps frames.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

void main() {
  testWidgets('schedule screen: no-schedule notice, preview, save', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await _pump(tester, e, const ScheduleSettingsScreen());

    expect(find.text('برنامه کلاس تنظیم نشده است'), findsOneWidget);
    // Legacy global setting (26) prefills expected sessions.
    expect(find.widgetWithText(TextField, '26'), findsOneWidget);

    for (final String d in <String>['شنبه', 'دوشنبه', 'چهارشنبه']) {
      await tester.tap(find.widgetWithText(FilterChip, d));
      await tester.pump();
    }
    await tester.enterText(find.widgetWithText(TextField, '26'), '۱۳');
    await tester.pump();
    // From today (the 13th): 13 Aban 1405 onwards, Sat/Mon/Wed, no earlier
    // schedule, so only 13, 16, 18, 20, 23, 25, 27, 30 → 8 sessions.
    expect(
      find.textContaining('با این روزها، ۸ جلسه برگزار می‌شود'),
      findsOneWidget,
    );
    expect(find.textContaining('برابر نیست'), findsOneWidget);

    // Choose "from the start of the month": 13 sessions, no warning.
    await tester.scrollUntilVisible(
      find.textContaining('از ابتدای ماه جاری'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.textContaining('از ابتدای ماه جاری'));
    await tester.pump();
    expect(
      find.textContaining('با این روزها، ۱۳ جلسه برگزار می‌شود'),
      findsOneWidget,
    );
    expect(find.textContaining('برابر نیست'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('ذخیره برنامه کلاس'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('ذخیره برنامه کلاس'));
    await tester.pumpAndSettle();
    expect(find.textContaining('دوباره محاسبه می‌شود'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'ذخیره'));
    await _settle(tester);

    final List<ScheduleVersion> rows = (await tester.runAsync(
      () => e.db.select(e.db.scheduleVersions).get(),
    ))!;
    expect(rows.single.effectiveFrom, j(1).key);
    expect(rows.single.expectedSessions, 13);
    expect(rows.single.weekdaysMask, 0x15);
  });

  testWidgets('dashboard card: close today with taps kept, then undo', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await tester.runAsync(() async {
      await _schedule(e);
      final int a = await _member(e, 'ورزشکار الف');
      await _member(e, 'ورزشکار ب');
      await e.repo.addManualPresence(
        profileId: e.profileId,
        userId: a,
        day: kToday,
        reason: 'کارت نداشت',
      );
    });
    await _pump(tester, e, const Scaffold(body: TodayClassCard()));

    expect(find.text('امروز: روز کلاس'), findsOneWidget);
    expect(find.text('حاضر ۱ • هنوز کارت نزده ۱'), findsOneWidget);

    await tester.tap(find.text('امروز باشگاه تعطیل بود'));
    await tester.pumpAndSettle();
    expect(find.text('حضورهای ثبت‌شده این روز: ۱ نفر'), findsOneWidget);
    expect(find.textContaining('پاک نمی‌شود'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'تعطیل رسمی');
    await tester.tap(find.text('تعطیل اعلام شود'));
    await _settle(tester);

    expect(find.text('امروز: تعطیل'), findsOneWidget);
    expect(find.text('۱ حضور ثبت شده (خارج از جلسه)'), findsOneWidget);
    final List<AttendanceRecord> taps = (await tester.runAsync(
      () => e.db.select(e.db.attendanceRecords).get(),
    ))!;
    expect(taps, hasLength(1));

    await tester.tap(find.text('لغو تعطیلی امروز'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'لغو تعطیلی'));
    await _settle(tester);
    expect(find.text('امروز: روز کلاس'), findsOneWidget);
  });

  testWidgets('no schedule: dashboard card asks to set it', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await _pump(tester, e, const Scaffold(body: TodayClassCard()));
    expect(find.text('امروز: برنامه تنظیم نشده'), findsOneWidget);
    expect(find.text('تنظیم برنامه کلاس'), findsOneWidget);
  });

  testWidgets('day detail: absent member gets a manual presence', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await tester.runAsync(() async {
      await _schedule(e);
      await _member(e, 'ورزشکار الف');
    });
    await _pump(tester, e, DayDetailScreen(day: j(11)));

    expect(find.text('روز کلاس'), findsOneWidget);
    expect(find.text('غایب'), findsOneWidget);
    expect(find.text('حاضر ۰ از ۱ • غایب ۱'), findsOneWidget);

    await tester.tap(find.byTooltip('ثبت حضور دستی'));
    await tester.pumpAndSettle();
    // Confirm stays disabled until a reason is typed.
    final Finder confirm = find.widgetWithText(FilledButton, 'ثبت حضور');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'کارت همراه نداشت');
    await tester.pump();
    await tester.tap(confirm);
    await _settle(tester);

    expect(find.text('حاضر ۱ از ۱ • غایب ۰'), findsOneWidget);
    expect(find.textContaining('ثبت دستی: کارت همراه نداشت'), findsOneWidget);
  });

  testWidgets('day detail: extra session on a Friday', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await tester.runAsync(() async {
      await _schedule(e);
      await _member(e, 'ورزشکار الف');
    });
    await _pump(tester, e, DayDetailScreen(day: j(8)));
    expect(find.text('بدون کلاس'), findsOneWidget);
    await tester.tap(find.text('جلسه فوق‌العاده'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'ثبت جلسه'));
    await _settle(tester);
    expect(find.text('جلسه فوق‌العاده'), findsWidgets);
    expect(find.text('تغییر دستی'), findsOneWidget);
    expect(find.text('غایب'), findsOneWidget);
  });

  testWidgets('audit log shows Persian descriptions', (
    WidgetTester tester,
  ) async {
    final _Env e = await _env(tester);
    await tester.runAsync(() async {
      await _schedule(e);
      await e.repo.setDayOverride(
        profileId: e.profileId,
        day: j(9),
        type: rules.DayOverrideType.closed,
        note: 'مسابقه',
      );
    });
    await _pump(tester, e, const AuditLogScreen());
    expect(find.text('تعطیلی ۱۴۰۵/۰۸/۰۹ (مسابقه)'), findsOneWidget);
    expect(
      find.text('برنامه کلاس از ۱۴۰۵/۰۸/۰۱: شنبه، دوشنبه، چهارشنبه، ۱۳ جلسه'),
      findsOneWidget,
    );
  });
}
