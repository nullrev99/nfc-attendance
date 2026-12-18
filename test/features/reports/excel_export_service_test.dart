import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/attendance_rules.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/day_key.dart';
import 'package:nfc_attendance/features/attendance/domain/rules/persian_weekday.dart';
import 'package:nfc_attendance/features/reports/data/excel_export_service_impl.dart';
import 'package:nfc_attendance/features/reports/data/form_template_writer.dart';
import 'package:nfc_attendance/features/reports/domain/excel_export_service.dart';
import 'package:nfc_attendance/features/reports/domain/monthly_report_item.dart';
import 'package:nfc_attendance/features/schedule/domain/class_day_models.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../support/aban_fixture.dart';

final List<int> templateBytes = File(
  ExcelExportServiceImpl.templateAsset,
).readAsBytesSync();
final Archive template = ZipDecoder().decodeBytes(templateBytes);

String part(Archive a, String name) =>
    utf8.decode(a.findFile(name)!.content as List<int>);

/// Everything the tests need to look at in one export.
final class Export {
  Export(this.bytes)
    : archive = ZipDecoder().decodeBytes(bytes),
      sheet = XmlDocument.parse(
        utf8.decode(
          ZipDecoder()
                  .decodeBytes(bytes)
                  .findFile('xl/worksheets/sheet1.xml')!
                  .content
              as List<int>,
        ),
      );

  final List<int> bytes;
  final Archive archive;
  final XmlDocument sheet;

  XmlElement? cell(String ref) {
    for (final XmlElement c in sheet.findAllElements('c')) {
      if (c.getAttribute('r') == ref) return c;
    }
    return null;
  }

  String? text(String ref) {
    final XmlElement? c = cell(ref);
    if (c == null) return null;
    final XmlElement? t = c.findAllElements('t').firstOrNull;
    if (t != null) return t.innerText;
    return c.getElement('v')?.innerText;
  }

  String? formula(String ref) => cell(ref)?.getElement('f')?.innerText;
  String? style(String ref) => cell(ref)?.getAttribute('s');
  String workbook() => part(archive, 'xl/workbook.xml');
}

Export export(MonthlyReport r) =>
    Export(const FormTemplateWriter().write(r, templateBytes));

Export exportBlank(MonthlyReport r) =>
    Export(const FormTemplateWriter().write(r, templateBytes, blankForm: true));

MonthlyReport aban({List<DayOverride> overrides = const <DayOverride>[]}) =>
    MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: abanInputs(overrides: overrides),
      today: afterAban,
    );

/// One schedule from 1400, Sat/Mon/Wed, and [n] members present at every
/// planned day of [month].
MonthlyReport generic(
  int year,
  int month, {
  int members = 2,
  WeekdaySet? weekdays,
}) {
  final DayRange range = DayRange.jalaliMonth(year, month);
  final WeekdaySet wd = weekdays ?? satMonWed;
  final Set<DayKey> all = range.days
      .where((DayKey d) => wd.contains(PersianWeekday.of(d)))
      .toSet();
  final List<RosterMember> roster = <RosterMember>[
    for (int i = 1; i <= members; i++)
      RosterMember(
        userId: i,
        fullName: 'ورزشکار شماره ${i.toString().padLeft(3, '0')}',
        isActive: true,
        membership: <MembershipPeriod>[
          MembershipPeriod(start: DayKey.fromJalali(1400, 1, 1)),
        ],
        presentDays: i.isEven ? all : all.take(1).toSet(),
      ),
  ];
  return MonthlyReport.build(
    month: JalaliMonth(year: year, month: month),
    inputs: PeriodInputs(
      schedule: ProfileSchedule(
        profileId: 1,
        profileName: 'پایگاه آزمایشی',
        versions: <StoredScheduleVersion>[
          StoredScheduleVersion(
            id: 1,
            version: ScheduleVersion(
              effectiveFrom: DayKey.fromJalali(1400, 1, 1),
              weekdays: wd,
              expectedSessions: 13,
            ),
            createdAt: DateTime(2021),
          ),
        ],
        header: const ProfileFormHeader(),
      ),
      overrides: const <DayOverride>[],
      roster: roster,
      presences: const <PresenceRecord>[],
    ),
    today: DayKey.fromJalali(1407, 1, 1),
  );
}

String label(DayKey d) {
  final j = d.toJalali();
  return '${j.year}/${j.month.toString().padLeft(2, '0')}/'
      '${j.day.toString().padLeft(2, '0')}';
}

/// Marks and totals in the file equal the rules' report, cell by cell.
void expectMatchesReport(Export e, MonthlyReport r) {
  expect(e.text('AG1'), '${r.heldSessions}');
  for (int i = 0; i < FormTemplateWriter.sessionSlots; i++) {
    final String c = FormTemplateWriter.col(5 + i);
    expect(
      e.text('${c}4'),
      i < r.sessions.length
          ? label(r.sessions[i])
          : '${r.month.year}/${r.month.month.toString().padLeft(2, '0')}/',
    );
  }
  for (int k = 0; k < r.items.length; k++) {
    final int row = 5 + k;
    final MonthlyReportItem it = r.items[k];
    expect(e.text('A$row'), '${k + 1}');
    expect(e.text('B$row'), it.user.fullName);
    int present = 0;
    for (int i = 0; i < FormTemplateWriter.sessionSlots; i++) {
      final String ref = '${FormTemplateWriter.col(5 + i)}$row';
      final String? got = e.text(ref);
      if (i >= r.sessions.length) {
        expect(got, isNull, reason: ref);
        continue;
      }
      final String? want = switch (it.markOn(r.sessions[i])) {
        SessionMark.present => 'ح',
        SessionMark.absent => 'غ',
        SessionMark.notExpected => null,
      };
      expect(got, want, reason: ref);
      if (got == 'ح') present++;
    }
    expect(present, it.presentCount);
    expect(e.text('AE$row'), '${it.presentCount}');
    expect(e.formula('AE$row'), 'COUNTIF(F$row:AD$row,"ح")');
    if (r.heldSessions > 0) {
      expect(e.formula('AF$row'), 'AE$row/\$AG\$1');
      expect(double.parse(e.text('AF$row')!), closeTo(it.rate!, 1e-12));
    } else {
      expect(e.cell('AF$row')!.children, isEmpty);
    }
  }
  final int last = r.items.isEmpty ? 4 : 4 + r.items.length;
  expect(e.cell('A${last + 1}'), isNull);
  expect(
    e.sheet.findAllElements('dimension').single.getAttribute('ref'),
    'A1:AI$last',
  );
  expect(e.workbook(), contains("!\$A\$1:\$AF\$$last</definedName>"));
}

void main() {
  group('template asset', () {
    test('is macro-free, single-sheet and holds no data rows', () {
      final List<String> names = template.files
          .map((ArchiveFile f) => f.name)
          .toList();
      expect(names.where((String n) => n.contains('vba')), isEmpty);
      expect(names, isNot(contains('xl/sharedStrings.xml')));
      expect(names, isNot(contains('xl/calcChain.xml')));
      expect(
        part(template, '[Content_Types].xml'),
        isNot(contains('macroEnabled')),
      );
      final String s = part(template, 'xl/worksheets/sheet1.xml');
      expect(RegExp(r'<row r="(\d+)"').allMatches(s).length, 4);
      expect(s, isNot(contains('کل!')));
      expect(part(template, 'xl/workbook.xml'), isNot(contains('absPath')));
    });

    test('is unbranded: no images, drawings or leftover header values', () {
      final List<String> names = template.files
          .map((ArchiveFile f) => f.name)
          .toList();
      expect(
        names.where(
          (String n) =>
              n.startsWith('xl/media/') ||
              n.startsWith('xl/drawings/') ||
              n.contains('vml') ||
              n.contains('vba'),
        ),
        isEmpty,
      );
      for (final String name in names) {
        final ArchiveFile? file = template.findFile(name);
        if (file == null || !name.endsWith('.xml') && !name.endsWith('.rels')) {
          continue;
        }
        final String xml = part(template, name);
        expect(xml, isNot(contains('<drawing')), reason: name);
        expect(xml, isNot(contains('<legacyDrawing')), reason: name);
        expect(xml, isNot(contains('macroEnabled')), reason: name);
      }
      final String sheet = part(template, 'xl/worksheets/sheet1.xml');
      final Set<String> texts = RegExp(
        r'<t[^>]*>([^<]*)</t>',
      ).allMatches(sheet).map((RegExpMatch m) => m.group(1)!).toSet();
      expect(texts, <String>{
        'لیست حضور و غیاب در سال 1405',
        'تعداد جلسات تشکیل شده',
        'رشته:',
        'پایگاه:',
        'ساعت:',
        'رده سنی:',
        'ماه:',
        'مشخصات ورزشکاران',
        'تاریخ',
        'ردیف',
        'نام و نام خانوادگی',
        'کد ملی',
        'سایز',
        'سال تولد',
        'مجموع حضور',
        'درصد حضور',
        'رده سنی',
        'منتخب',
        'سال ورود',
      });
    });
  });

  group('Aban 1405 export', () {
    late MonthlyReport r;
    late Export e;
    setUp(() {
      r = aban();
      e = export(r);
    });

    test('keeps every untouched part byte for byte', () {
      for (final String name in <String>[
        'xl/styles.xml',
        'xl/theme/theme1.xml',
        'docProps/core.xml',
        '[Content_Types].xml',
      ]) {
        expect(
          e.archive.findFile(name)!.content,
          template.findFile(name)!.content,
          reason: name,
        );
      }
    });

    test('layout: RTL, freeze, merges, widths, print setup as the form', () {
      final String s = part(e.archive, 'xl/worksheets/sheet1.xml');
      final String t = part(template, 'xl/worksheets/sheet1.xml');
      String between(String x, String a, String b) =>
          x.substring(x.indexOf(a), x.indexOf(b) + b.length);
      expect(
        between(s, '<sheetViews>', '</sheetViews>'),
        between(t, '<sheetViews>', '</sheetViews>'),
      );
      expect(between(s, '<cols>', '</cols>'), between(t, '<cols>', '</cols>'));
      expect(
        between(s, '<mergeCells', '</mergeCells>'),
        between(t, '<mergeCells', '</mergeCells>'),
      );
      expect(
        between(s, '<printOptions', '</worksheet>'),
        between(t, '<printOptions', '</worksheet>'),
      );
      expect(s, contains('rightToLeft="1"'));
      expect(s, contains('<pane ySplit="4" topLeftCell="A5"'));
      expect(
        s,
        contains('<col min="3" max="3" width="15.28515625" hidden="1"'),
      );
      expect(
        s,
        contains(
          'paperSize="9" scale="83" fitToHeight="0" orientation="landscape"',
        ),
      );
      expect(e.workbook(), contains("<sheet name=\"8\""));
      expect(e.workbook(), contains("'8'!\$1:\$4"));
      expect(
        e.sheet
            .findAllElements('mergeCell')
            .map((XmlElement m) => m.getAttribute('ref'))
            .toSet(),
        <String>{
          'A1:AF1',
          'D2:F2',
          'I2:N2',
          'Q2:S2',
          'T2:X2',
          'Z2:AD2',
          'F3:AF3',
        },
      );
    });

    test('header cells carry the month, profile and their template styles', () {
      expect(e.text('A1'), 'لیست حضور و غیاب در سال 1405');
      expect(e.archive.findFile('xl/media/image2.png'), isNull);
      expect(e.archive.findFile('xl/drawings/drawing1.xml'), isNull);
      expect(
        part(e.archive, 'xl/worksheets/sheet1.xml'),
        isNot(contains('<drawing')),
      );
      expect(e.style('A1'), '60');
      expect(e.text('B2'), 'رشته: فوتبال');
      expect(e.text('D2'), 'پایگاه: پایگاه آزمایشی');
      expect(e.text('I2'), 'ساعت: ۱۶ تا ۱۸');
      expect(e.text('T2'), 'زیر ۱۲ سال');
      expect(e.style('T2'), '64');
      expect(e.text('Z2'), 'ماه: آبان');
      expect(e.text('AG1'), '13');
      expect(e.style('AG1'), '49');
      expect(e.text('AI1'), 'تعداد جلسات تشکیل شده');
      expect(e.text('F4'), '1405/08/02');
      expect(e.text('R4'), '1405/08/30');
      expect(e.text('S4'), '1405/08/');
      expect(e.style('F4'), '12');
      for (final String ref in <String>[
        'A4',
        'B4',
        'C4',
        'D4',
        'E4',
        'AE4',
        'AF4',
      ]) {
        expect(e.text(ref), isNotNull, reason: ref);
      }
      expect(e.text('AE4'), 'مجموع حضور');
      expect(e.text('AF4'), 'درصد حضور');
    });

    test('rows: order, marks, totals and percent equal the rules', () {
      expectMatchesReport(e, r);
      expect(e.text('B5'), r.items.first.user.fullName);
      // Data-cell styles from the template.
      expect(e.style('A5'), '6');
      expect(e.style('B5'), '42');
      expect(e.style('F5'), '45');
      expect(e.style('S5'), '9');
      expect(e.style('AE5'), '21');
      expect(e.style('AF5'), '47');
      // Totals cross-check against the domain service.
      int sum = 0;
      for (int k = 0; k < r.items.length; k++) {
        sum += int.parse(e.text('AE${5 + k}')!);
      }
      expect(sum, r.totalPresent);
    });

    test('opens with an independent reader and is deterministic', () {
      final xl.Excel book = xl.Excel.decodeBytes(e.bytes);
      expect(book.tables.keys, <String>['8']);
      expect(export(aban()).bytes, e.bytes);
    });
  });

  test('closure and extra session change the session columns', () {
    final MonthlyReport r = aban(
      overrides: <DayOverride>[
        DayOverride(day: j(9), type: DayOverrideType.closed),
        DayOverride(day: j(8), type: DayOverrideType.extraSession),
      ],
    );
    final Export e = export(r);
    expect(r.heldSessions, 13);
    expect(e.text('I4'), '1405/08/08');
    expect(
      List<String?>.generate(
        13,
        (int i) => e.text('${FormTemplateWriter.col(5 + i)}4'),
      ),
      isNot(contains('1405/08/09')),
    );
    expectMatchesReport(e, r);
  });

  test('31, 30 and 29/30-day months', () {
    for (final (int y, int m) in <(int, int)>[
      (1406, 1),
      (1405, 7),
      (1405, 12),
    ]) {
      final MonthlyReport r = generic(y, m);
      final Export e = export(r);
      expect(r.heldSessions, inInclusiveRange(12, 14), reason: '$y/$m');
      expect(e.workbook(), contains('<sheet name="$m"'));
      expectMatchesReport(e, r);
      for (final DayKey d in r.sessions) {
        expect(d.toJalali().month, m);
      }
    }
  });

  test('multi-page roster keeps numbering, print titles and print area', () {
    final MonthlyReport r = generic(1405, 8, members: 120);
    final Export e = export(r);
    expectMatchesReport(e, r);
    expect(e.text('A124'), '120');
    expect(e.workbook(), contains("'8'!\$1:\$4"));
    expect(e.workbook(), contains("'8'!\$A\$4:\$AM\$124"));
    expect(
      e.sheet.findAllElements('autoFilter').single.getAttribute('ref'),
      'A4:AM124',
    );
  });

  test('empty roster gives a valid empty form', () {
    final MonthlyReport r = aban().where((MonthlyReportItem e) => false);
    final Export e = export(r);
    expectMatchesReport(e, r);
    expect(xl.Excel.decodeBytes(e.bytes).tables.keys, <String>['8']);
  });

  test('no session held: empty percent, no division by zero', () {
    final MonthlyReport r = MonthlyReport.build(
      month: const JalaliMonth(year: 1405, month: 8),
      inputs: abanInputs(withSchedule: false),
      today: afterAban,
    );
    final Export e = export(r);
    expect(e.text('AG1'), '0');
    expectMatchesReport(e, r);
  });

  test('names are escaped once; forbidden characters dropped', () {
    final MonthlyReport base = aban();
    const String tricky = 'R&D <سارا> "نیک\u200cنام"\u0001';
    final MonthlyReportItem first = base.items.first;
    final MonthlyReport r = MonthlyReport(
      month: base.month,
      profileId: base.profileId,
      profileName: 'A&B',
      header: const ProfileFormHeader(baseName: 'پایگاه <۱> & ۲'),
      today: base.today,
      sessions: base.sessions,
      items: <MonthlyReportItem>[
        MonthlyReportItem(
          user: UserEntity(
            id: 9,
            profileId: 1,
            fullName: tricky,
            ageGroup: 'زیر ۱۲ سال',
            sport: 'فوتبال',
            isActive: true,
            createdAt: DateTime(2026),
            details: const UserFormDetails(
              nationalCode: '0012345679',
              birthYear: 1393,
              size: 'M',
              entryYear: 1404,
              isSelected: true,
            ),
          ),
          marksBySession: first.marksBySession,
          presentCount: first.presentCount,
          absentCount: first.absentCount,
          rate: first.rate,
          memberRate: first.memberRate,
          presencesOutsideSessions: 0,
        ),
      ],
      expectedSessions: base.expectedSessions,
      remainingPlannedSessions: 0,
      scheduledClassDays: base.scheduledClassDays,
      closedClassDays: 0,
      extraSessions: 0,
      warnings: const <ReportWarning>[],
    );
    final Export e = export(r);
    expect(e.text('B5'), 'R&D <سارا> "نیک\u200cنام"');
    expect(e.text('D2'), 'پایگاه: پایگاه <۱> & ۲');
    expect(
      part(e.archive, 'xl/worksheets/sheet1.xml'),
      isNot(contains('&amp;amp;')),
    );
    // Hidden C keeps the national code as text (leading zeros intact).
    expect(e.text('C5'), '0012345679');
    expect(e.text('D5'), 'M');
    expect(e.text('E5'), '1393');
    expect(e.text('AH5'), 'منتخب');
    expect(e.text('AI5'), '1404');
  });

  test('more sessions than the form has columns is refused clearly', () {
    final MonthlyReport r = generic(
      1406,
      1,
      weekdays: WeekdaySet.of(PersianWeekday.values),
    );
    expect(r.heldSessions, 31);
    expect(
      () => const FormTemplateWriter().write(r, templateBytes),
      throwsA(isA<FormCapacityException>()),
    );
  });

  group('blank form export', () {
    test('keeps roster, header, dates and formulas; session marks empty', () {
      final MonthlyReport r = aban();
      final Export full = export(r);
      final Export e = exportBlank(r);

      expect(e.text('A1'), full.text('A1'));
      expect(e.text('B2'), full.text('B2'));
      expect(e.text('D2'), full.text('D2'));
      expect(e.text('I2'), full.text('I2'));
      expect(e.text('T2'), full.text('T2'));
      expect(e.text('Z2'), full.text('Z2'));
      expect(e.text('AG1'), '${r.heldSessions}');
      for (final String ref in <String>[
        'A4',
        'B4',
        'C4',
        'D4',
        'E4',
        'AE4',
        'AF4',
      ]) {
        expect(e.text(ref), full.text(ref), reason: ref);
      }
      for (int i = 0; i < FormTemplateWriter.sessionSlots; i++) {
        final String day = FormTemplateWriter.col(5 + i);
        expect(e.text('${day}4'), full.text('${day}4'));
        expect(e.style('${day}4'), full.style('${day}4'));
      }

      for (int k = 0; k < r.items.length; k++) {
        final int row = 5 + k;
        final MonthlyReportItem it = r.items[k];
        expect(e.text('A$row'), '${k + 1}');
        expect(e.text('B$row'), it.user.fullName);
        expect(e.text('C$row'), full.text('C$row'));
        expect(e.text('D$row'), full.text('D$row'));
        expect(e.text('E$row'), full.text('E$row'));
        expect(e.text('AG$row'), full.text('AG$row'));
        expect(e.text('AH$row'), full.text('AH$row'));
        expect(e.text('AI$row'), full.text('AI$row'));
        for (int i = 0; i < FormTemplateWriter.sessionSlots; i++) {
          final String ref = '${FormTemplateWriter.col(5 + i)}$row';
          final XmlElement? cell = e.cell(ref);
          expect(cell, isNotNull, reason: ref);
          expect(cell!.children, isEmpty, reason: ref);
          expect(cell.getAttribute('t'), isNull, reason: ref);
          expect(e.style(ref), full.style(ref), reason: ref);
        }
        expect(e.formula('AE$row'), 'COUNTIF(F$row:AD$row,"ح")');
        expect(e.text('AE$row'), '0');
        expect(e.formula('AF$row'), 'AE$row/\$AG\$1');
        expect(e.text('AF$row'), '0');
      }
      final int last = 4 + r.items.length;
      expect(e.cell('A${last + 1}'), isNull);
      expect(
        e.sheet.findAllElements('dimension').single.getAttribute('ref'),
        'A1:AI$last',
      );
      expect(e.workbook(), contains("!\$A\$1:\$AF\$$last</definedName>"));
      expect(e.workbook(), contains('<sheet name="8"'));
    });

    test('is deterministic and readable; capacity is still enforced', () {
      final MonthlyReport r = generic(1405, 8, members: 6);
      final Export a = exportBlank(r);
      final Export b = exportBlank(r);
      expect(a.bytes, b.bytes);
      expect(xl.Excel.decodeBytes(a.bytes).tables.keys, <String>['8']);
      final MonthlyReport tooMany = generic(
        1406,
        1,
        weekdays: WeekdaySet.of(PersianWeekday.values),
      );
      expect(
        () => const FormTemplateWriter().write(
          tooMany,
          templateBytes,
          blankForm: true,
        ),
        throwsA(isA<FormCapacityException>()),
      );
    });

    test('no session held leaves the percent cell empty', () {
      final MonthlyReport r = MonthlyReport.build(
        month: const JalaliMonth(year: 1405, month: 8),
        inputs: abanInputs(withSchedule: false),
        today: afterAban,
      );
      final Export e = exportBlank(r);
      expect(e.text('AG1'), '0');
      expect(e.text('AE5'), '0');
      expect(e.formula('AE5'), 'COUNTIF(F5:AD5,"ح")');
      expect(e.cell('AF5')!.children, isEmpty);
    });
  });

  group('ExcelExportServiceImpl', () {
    late Directory tempDir;
    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('nfc_excel_');
    });
    tearDown(() => tempDir.delete(recursive: true));

    ExcelExportServiceImpl service({
      void Function(String, String, String)? onShare,
    }) => ExcelExportServiceImpl(
      documentsDirectoryProvider: () async => tempDir,
      shareFile: (String path, String subject, String text) async =>
          onShare?.call(path, subject, text),
      templateBytes: () async => templateBytes,
    );

    test('saves under a safe name and shares it', () async {
      String? shared;
      String? subject;
      String? text;
      final result = await service(
        onShare: (String p, String s, String t) {
          shared = p;
          subject = s;
          text = t;
        },
      ).exportAndShare(report: aban(), organizationName: 'باشگاه آزمایشی');
      expect(result.isSuccess, isTrue);
      final String path = result.valueOrNull!;
      expect(p.basename(path), 'Attendance_Report_پایگاه آزمایشی_1405_08.xlsx');
      expect(shared, path);
      expect(subject, startsWith('گزارش حضور و غیاب'));
      expect(text, startsWith('گزارش ماهانه حضور و غیاب'));
      expect(File('$path.part').existsSync(), isFalse);
      expect(await File(path).readAsBytes(), export(aban()).bytes);
    });

    test('blank mode uses the blank file name, text and bytes', () async {
      String? shared;
      String? subject;
      String? text;
      final result =
          await service(
            onShare: (String p, String s, String t) {
              shared = p;
              subject = s;
              text = t;
            },
          ).exportAndShare(
            report: aban(),
            organizationName: 'باشگاه آزمایشی',
            mode: ExcelExportMode.blank,
          );
      expect(result.isSuccess, isTrue);
      final String path = result.valueOrNull!;
      expect(
        p.basename(path),
        'Attendance_BlankForm_پایگاه آزمایشی_1405_08.xlsx',
      );
      expect(shared, path);
      expect(subject, startsWith('فرم خام حضور و غیاب'));
      expect(text, startsWith('فرم خام ماهانه حضور و غیاب'));
      expect(File('$path.part').existsSync(), isFalse);
      expect(await File(path).readAsBytes(), exportBlank(aban()).bytes);
    });

    test('profile names are sanitized for Android and Windows', () {
      expect(ExcelExportServiceImpl.safeFileName('شعبه/شمال'), 'شعبه_شمال');
      expect(ExcelExportServiceImpl.safeFileName('a:b*c?. '), 'a_b_c_');
      expect(ExcelExportServiceImpl.safeFileName('  '), 'Profile');
    });

    test('capacity problem becomes a Persian failure', () async {
      final result = await service().exportAndShare(
        report: generic(
          1406,
          1,
          weekdays: WeekdaySet.of(PersianWeekday.values),
        ),
        organizationName: 'x',
      );
      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ExportFailure>());
      expect(result.failureOrNull!.message, contains('۲۵'));
    });
  });

  // Proof package: set NFC_SAMPLES_DIR to write the synthetic samples.
  test('writes synthetic sample exports when asked', () {
    final String? dir = Platform.environment['NFC_SAMPLES_DIR'];
    final Map<String, MonthlyReport> samples = <String, MonthlyReport>{
      'sample_aban_1405': aban(),
      'sample_closure_and_extra': aban(
        overrides: <DayOverride>[
          DayOverride(day: j(9), type: DayOverrideType.closed),
          DayOverride(day: j(8), type: DayOverrideType.extraSession),
        ],
      ),
      'sample_31_days_farvardin_1406': generic(1406, 1, members: 12),
      'sample_30_days_mehr_1405': generic(1405, 7, members: 12),
      'sample_esfand_1405': generic(1405, 12, members: 12),
      'sample_multi_page_120': generic(1405, 8, members: 120),
      'sample_empty_roster': aban().where((MonthlyReportItem e) => false),
    };
    for (final MapEntry<String, MonthlyReport> e in samples.entries) {
      final List<int> bytes = export(e.value).bytes;
      expect(bytes, isNotEmpty);
      if (dir != null) {
        File(p.join(dir, '${e.key}.xlsx')).writeAsBytesSync(bytes);
      }
      final List<int> blank = exportBlank(e.value).bytes;
      expect(blank, isNotEmpty);
      if (dir != null) {
        File(p.join(dir, '${e.key}_blank.xlsx')).writeAsBytesSync(blank);
      }
    }
  });
}
