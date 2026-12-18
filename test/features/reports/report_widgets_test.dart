import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/reports/presentation/reports_screen.dart';

import '../../support/aban_fixture.dart';

Future<void> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
      child: MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('mismatch warning names both numbers and the breakdown', (
    WidgetTester tester,
  ) async {
    final MonthlyReport r = MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: abanInputs(
        overrides: <DayOverride>[
          DayOverride(day: j(9), type: DayOverrideType.closed),
        ],
      ),
      today: afterAban,
    );
    await _show(
      tester,
      Column(
        children: <Widget>[
          ReportSummaryCard(report: r),
          for (final ReportWarning w in r.warnings)
            ReportWarningTile(report: r, warning: w),
        ],
      ),
    );
    expect(
      find.textContaining('تعداد جلسات (۱۲) با تعداد مورد انتظار (۱۳)'),
      findsOneWidget,
    );
    expect(find.textContaining('تعطیل ۱'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no schedule and month in progress are both explained', (
    WidgetTester tester,
  ) async {
    final MonthlyReport r = MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: abanInputs(withSchedule: false),
      today: j(16),
    );
    await _show(
      tester,
      Column(
        children: <Widget>[
          ReportSummaryCard(report: r),
          for (final ReportWarning w in r.warnings)
            ReportWarningTile(report: r, warning: w),
        ],
      ),
    );
    expect(find.textContaining('برنامه‌ی کلاس تعیین نشده'), findsOneWidget);
    expect(find.textContaining('کسی برای امروز غیبت نمی‌خورد'), findsOneWidget);
    expect(find.textContaining('میانگین حضور: —'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
