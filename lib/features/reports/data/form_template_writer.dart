import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../attendance/domain/rules/attendance_rules.dart';
import '../../attendance/domain/rules/day_key.dart';
import '../domain/monthly_report_item.dart';

/// Thrown when a month cannot be written into the form as it is.
final class FormCapacityException implements Exception {
  const FormCapacityException(this.heldSessions);

  final int heldSessions;
}

/// Fills the bundled monthly attendance form with a [MonthlyReport].
///
/// The form comes from `assets/excel/report_template.xlsx` — a clean,
/// unbranded single-sheet template with no macros, images or personal data.
/// Styles, column widths, merges, freeze pane and print setup are kept as
/// they are; only cell values, the data rows and the ranges that depend on
/// the row count change. See `docs/EXCEL_TEMPLATE_MAP.md` for the layout.
///
/// Pure and deterministic: the same report and template give the same bytes.
final class FormTemplateWriter {
  const FormTemplateWriter();

  /// Session columns the form has: F … AD.
  static const int sessionSlots = 25;
  static const int firstSessionCol = 5; // F, 0-based
  static const int firstDataRow = 5;

  static const String _sheetPath = 'xl/worksheets/sheet1.xml';
  static const String _workbookPath = 'xl/workbook.xml';

  // Style ids from the template's styles.xml (cellXfs).
  static const int _sRowNo = 6;
  static const int _sName = 42;
  static const int _sText = 15;
  static const int _sMark = 45;
  static const int _sEmptySlot = 9;
  static const int _sTotal = 21;
  static const int _sPercent = 47;
  static const int _sHeld = 49;
  static const int _sDateHead = 12;

  /// [blankForm] builds the same form with the roster, headers and date
  /// columns in place, but every session cell (F…AD) left empty for manual
  /// filling. The count/percentage formulas stay live with a cached value of
  /// zero, so typing «ح» into a blank cell updates the totals in Excel.
  Uint8List write(
    MonthlyReport report,
    List<int> templateBytes, {
    bool blankForm = false,
  }) {
    if (report.heldSessions > sessionSlots) {
      throw FormCapacityException(report.heldSessions);
    }
    final Archive template = ZipDecoder().decodeBytes(templateBytes);
    final int lastRow = report.items.isEmpty
        ? firstDataRow - 1
        : firstDataRow + report.items.length - 1;
    final String sheetName = '${report.month.month}';

    final Archive out = Archive();
    for (final ArchiveFile f in template.files) {
      if (!f.isFile) continue;
      List<int> data = f.content as List<int>;
      if (f.name == _sheetPath) {
        data = utf8.encode(
          _sheet(utf8.decode(data), report, lastRow, blankForm: blankForm),
        );
      } else if (f.name == _workbookPath) {
        data = utf8.encode(_workbook(utf8.decode(data), sheetName, lastRow));
      }
      final ArchiveFile copy = ArchiveFile(f.name, data.length, data)
        ..lastModTime = _fixedDosTime;
      out.addFile(copy);
    }
    return Uint8List.fromList(ZipEncoder().encode(out)!);
  }

  /// 1980-01-01 00:00 in DOS format, so output is byte-stable.
  static const int _fixedDosTime = (0 << 25) | (1 << 21) | (1 << 16);

  String _workbook(String xml, String sheetName, int lastRow) {
    final String q = "'${_x(sheetName)}'";
    return xml
        .replaceFirst('<sheet name="8"', '<sheet name="${_x(sheetName)}"')
        .replaceFirst("'8'!\$A\$4:\$AM\$4", '$q!\$A\$4:\$AM\$$lastRow')
        .replaceFirst("'8'!\$A\$1:\$AF\$4", '$q!\$A\$1:\$AF\$$lastRow')
        .replaceFirst("'8'!\$1:\$4", '$q!\$1:\$4');
  }

  String _sheet(
    String xml,
    MonthlyReport r,
    int lastRow, {
    required bool blankForm,
  }) {
    String s = xml;
    final int year = r.month.year;
    final String mm = r.month.month.toString().padLeft(2, '0');

    s = _setCell(s, 'A1', _str('A1', 60, 'لیست حضور و غیاب در سال $year'));
    s = _setCell(s, 'AG1', _num('AG1', _sHeld, r.heldSessions));
    s = _setCell(s, 'B2', _str('B2', 13, 'رشته: ${_sport(r)}'));
    s = _setCell(s, 'D2', _str('D2', 62, 'پایگاه: ${_base(r)}'));
    s = _setCell(
      s,
      'I2',
      _str('I2', 62, 'ساعت: ${r.header.classHours?.trim() ?? ''}'),
    );
    final String age = r.header.ageGroup?.trim() ?? '';
    s = _setCell(
      s,
      'T2',
      age.isEmpty ? '<c r="T2" s="64"/>' : _str('T2', 64, age),
    );
    s = _setCell(s, 'Z2', _str('Z2', 62, 'ماه: ${r.month.monthName}'));
    for (int i = 0; i < sessionSlots; i++) {
      final String ref = '${col(firstSessionCol + i)}4';
      final String head = i < r.sessions.length
          ? _dateLabel(r.sessions[i])
          : '$year/$mm/';
      s = _setCell(s, ref, _str(ref, _sDateHead, head));
    }

    final StringBuffer rows = StringBuffer();
    for (int i = 0; i < r.items.length; i++) {
      rows.write(
        _dataRow(firstDataRow + i, i + 1, r, r.items[i], blankForm: blankForm),
      );
    }
    s = s.replaceFirst('</sheetData>', '$rows</sheetData>');
    s = s.replaceFirst(
      '<dimension ref="A1:AI4"/>',
      '<dimension ref="A1:AI$lastRow"/>',
    );
    s = s.replaceFirst(
      '<autoFilter ref="A4:AM4">',
      '<autoFilter ref="A4:AM$lastRow">',
    );
    return s;
  }

  String _dataRow(
    int row,
    int number,
    MonthlyReport r,
    MonthlyReportItem it, {
    required bool blankForm,
  }) {
    final StringBuffer b = StringBuffer(
      '<row r="$row" spans="1:37" ht="21" x14ac:dyDescent="0.45">',
    );
    b.write(_num('A$row', _sRowNo, number));
    b.write(_str('B$row', _sName, it.user.fullName));
    final String? code = it.user.details.nationalCode;
    b.write(
      code == null ? _empty('C$row', _sName) : _str('C$row', _sName, code),
    );
    final String? size = it.user.details.size;
    b.write(
      size == null || size.trim().isEmpty
          ? _empty('D$row', _sText)
          : _str('D$row', _sText, size.trim()),
    );
    final int? birth = it.user.details.birthYear;
    b.write(
      birth == null ? _empty('E$row', _sText) : _num('E$row', _sText, birth),
    );
    final int presentCount = blankForm ? 0 : it.presentCount;
    for (int i = 0; i < sessionSlots; i++) {
      final String ref = '${col(firstSessionCol + i)}$row';
      if (i >= r.sessions.length) {
        b.write(_empty(ref, _sEmptySlot));
        continue;
      }
      if (blankForm) {
        b.write(_empty(ref, _sMark));
        continue;
      }
      switch (it.markOn(r.sessions[i])) {
        case SessionMark.present:
          b.write(_str(ref, _sMark, 'ح'));
        case SessionMark.absent:
          b.write(_str(ref, _sMark, 'غ'));
        case SessionMark.notExpected:
          b.write(_empty(ref, _sMark));
      }
    }
    b.write(
      '<c r="AE$row" s="$_sTotal"><f>COUNTIF(F$row:AD$row,"ح")</f>'
      '<v>$presentCount</v></c>',
    );
    if (r.heldSessions == 0) {
      b.write(_empty('AF$row', _sPercent));
    } else {
      b.write(
        '<c r="AF$row" s="$_sPercent"><f>AE$row/\$AG\$1</f>'
        '<v>${_double(presentCount / r.heldSessions)}</v></c>',
      );
    }
    final String ageGroup = it.user.ageGroup.trim();
    b.write(
      ageGroup.isEmpty
          ? _empty('AG$row', _sText)
          : _str('AG$row', _sText, ageGroup),
    );
    b.write(
      it.user.details.isSelected
          ? _str('AH$row', _sText, 'منتخب')
          : _empty('AH$row', _sText),
    );
    final int? entry = it.user.details.entryYear;
    b.write(
      entry == null ? _empty('AI$row', _sText) : _num('AI$row', _sText, entry),
    );
    b.write('</row>');
    return b.toString();
  }

  static String _sport(MonthlyReport r) {
    final String? h = r.header.sport?.trim();
    if (h != null && h.isNotEmpty) return h;
    final Map<String, int> count = <String, int>{};
    for (final MonthlyReportItem e in r.items) {
      final String sp = e.user.sport.trim();
      if (sp.isNotEmpty) count[sp] = (count[sp] ?? 0) + 1;
    }
    if (count.isEmpty) return '';
    final List<MapEntry<String, int>> sorted = count.entries.toList()
      ..sort(
        (a, b) =>
            b.value != a.value ? b.value - a.value : a.key.compareTo(b.key),
      );
    return sorted.first.key;
  }

  static String _base(MonthlyReport r) {
    final String? h = r.header.baseName?.trim();
    return h != null && h.isNotEmpty ? h : r.profileName;
  }

  /// `1405/08/02`, Latin digits, as the form's headers are written.
  static String _dateLabel(DayKey d) {
    final j = d.toJalali();
    return '${j.year}/${j.month.toString().padLeft(2, '0')}/'
        '${j.day.toString().padLeft(2, '0')}';
  }

  /// Replaces the cell [ref] (self-closing or with content) in [xml].
  static String _setCell(String xml, String ref, String cell) {
    final RegExp re = RegExp(
      '<c r="$ref"(?: [^>]*?)?(?:/>|>.*?</c>)',
      dotAll: true,
    );
    final RegExpMatch? m = re.firstMatch(xml);
    if (m == null) throw StateError('template cell $ref missing');
    return xml.replaceRange(m.start, m.end, cell);
  }

  static String _str(String ref, int style, String text) {
    final String t = _x(text);
    final String space = text != text.trim() ? ' xml:space="preserve"' : '';
    return '<c r="$ref" s="$style" t="inlineStr"><is><t$space>$t</t></is></c>';
  }

  static String _num(String ref, int style, num v) =>
      '<c r="$ref" s="$style"><v>$v</v></c>';

  static String _empty(String ref, int style) => '<c r="$ref" s="$style"/>';

  static String _double(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toString();
  }

  /// XML escape, applied exactly once, dropping characters XML 1.0 forbids.
  static String _x(String v) {
    final StringBuffer b = StringBuffer();
    for (final int c in v.runes) {
      final bool allowed =
          c == 0x9 ||
          c == 0xA ||
          c == 0xD ||
          (c >= 0x20 && c <= 0xD7FF) ||
          (c >= 0xE000 && c <= 0xFFFD) ||
          (c >= 0x10000 && c <= 0x10FFFF);
      if (!allowed) continue;
      switch (c) {
        case 0x26:
          b.write('&amp;');
        case 0x3C:
          b.write('&lt;');
        case 0x3E:
          b.write('&gt;');
        case 0x22:
          b.write('&quot;');
        default:
          b.writeCharCode(c);
      }
    }
    return b.toString();
  }

  /// 0-based column index → letters (0 = A, 26 = AA).
  static String col(int index) {
    int n = index + 1;
    String out = '';
    while (n > 0) {
      final int r = (n - 1) % 26;
      out = String.fromCharCode(65 + r) + out;
      n = (n - 1) ~/ 26;
    }
    return out;
  }
}
