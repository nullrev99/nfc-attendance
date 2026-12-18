import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/theme/app_theme.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/users/presentation/member_month_card.dart';

import '../../support/aban_fixture.dart';

const JalaliMonth aban = JalaliMonth(year: 1405, month: 8);

MemberMonthView viewOf(
  int userId, {
  List<DayOverride> overrides = const <DayOverride>[],
}) => MemberMonthView.build(
  inputs: abanInputs(overrides: overrides),
  month: aban,
  today: afterAban,
  userId: userId,
);

Future<void> show(
  WidgetTester tester,
  MemberMonthView v, {
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width * 3, 2400 * 3 / 2.6 * 1.2);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        memberMonthProvider.overrideWith(
          (Ref ref, MemberMonthKey k) => AsyncData<MemberMonthView>(v),
        ),
      ],
      child: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: MemberMonthCard(profileId: 1, userId: 2),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('numbers equal the report for the same member', () {
    final MemberMonthView v = viewOf(2);
    final MonthlyReport r = MonthlyReport.build(
      month: aban,
      inputs: abanInputs(),
      today: afterAban,
    );
    final MonthlyReportItem fromReport = r.items.singleWhere(
      (MonthlyReportItem e) => e.user.id == 2,
    );
    expect(v.item!.presentCount, fromReport.presentCount);
    expect(v.item!.absentCount, fromReport.absentCount);
    expect(v.item!.rate, fromReport.rate);
    expect(v.item!.presentCount, 4);
  });

  test(
    'taps are classified: Friday is a non-class day, closed day shows closed',
    () {
      final MemberMonthView v = viewOf(
        2,
        overrides: <DayOverride>[
          DayOverride(day: j(9), type: DayOverrideType.closed),
        ],
      );
      DayClassification kindOn(int d) => v.taps
          .singleWhere(
            (({DayKey day, DayClassification kind}) t) => t.day == j(d),
          )
          .kind;
      expect(kindOn(8), DayClassification.notClassDay);
      expect(kindOn(9), DayClassification.closed);
      expect(kindOn(16), DayClassification.classDayHeld);
      // Newest first.
      expect(v.taps.first.day, j(23));
      expect(v.item!.presentCount, 3);
    },
  );

  test('joined mid-month: membership start is kept', () {
    final MemberMonthView v = viewOf(3);
    expect(v.membership.single.start, j(16));
    expect(v.item!.absentCount, 4); // 7 sessions from the 16th, present at 3
  });

  testWidgets(
    'renders at 1.3× on a 360dp phone without overflow; 48dp targets',
    (WidgetTester tester) async {
      await show(
        tester,
        viewOf(
          2,
          overrides: <DayOverride>[
            DayOverride(day: j(9), type: DayOverrideType.closed),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('این ماه — آبان'), findsOneWidget);
      expect(find.textContaining('حاضر: ۳'), findsOneWidget);
      expect(find.textContaining('در درصد حساب نمی‌شود'), findsNWidgets(2));
      expect(find.text('اصلاح حضور یک روز'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    },
  );
}
