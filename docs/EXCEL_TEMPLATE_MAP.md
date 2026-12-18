# Excel Template Map

The monthly Excel export is built from `assets/excel/report_template.xlsx`, a sanitized, unbranded single-sheet workbook. The exporter (`lib/features/reports/data/form_template_writer.dart`) does not create a workbook from scratch: it copies the template's parts and replaces only cell values, data rows, and the ranges that depend on the row count. Styles, column widths, merges, freeze panes, RTL layout, and print setup are preserved.

## 1. Template package

The normalized template contains 9 parts:

```
[Content_Types].xml
_rels/.rels
docProps/app.xml
docProps/core.xml
xl/_rels/workbook.xml.rels
xl/theme/theme1.xml
xl/styles.xml
xl/workbook.xml
xl/worksheets/sheet1.xml
```

It has **no** `xl/media/`, `xl/drawings/`, `xl/vbaProject.bin`, `xl/sharedStrings.xml`, `xl/calcChain.xml`, comments, VML, external links, or printer-settings parts. `docProps/core.xml` is replaced with a generic title and creator (`NFC Attendance`). The sheet holds only rows 1–4 and only generic labels.

### Rebuilding the template

`tool/sanitize_template.py` documents how the template is produced from a source workbook (offline, zip/XML only; macros are never executed):

```bash
python3 tool/sanitize_template.py <source.xlsx> [out.xlsx]
```

It:

1. Drops drawings, media, ActiveX/embedded objects, VML, external relationships, VBA, shared strings, and the calculation chain.
2. Removes `<drawing>` / `<legacyDrawing>` elements and their relationships and content types.
3. Replaces the fixed header cells with neutral placeholders and writes generic core properties.
4. Validates its own output: no embedded objects remain, no localized text survives outside the sheet and core properties, and the set of text values in the sheet is exactly the expected generic label set.

The script is idempotent: running it on the bundled `report_template.xlsx` produces byte-identical output.

## 2. Sheet frame and print setup

- Single worksheet whose sheet name is the month number (`1`…`12`); the template itself stores it as `8` and the exporter renames it.
- View: `rightToLeft="1"`, zoom 100; freeze pane at `ySplit=4`, top-left cell `A5` (rows 1–4 stay visible).
- Print: A4 (`paperSize=9`), landscape, `scale=83`, fit to one page wide (`fitToPage=1`, `fitToHeight=0`), horizontally centered.
- Margins (inches): left/right `0.2362`, top/bottom `0.1969`, header/footer `0.3150`. No header/footer text and no manual page breaks.
- Print area: `$A$1:$AF$<lastRow>`; print titles: rows `$1:$4`; AutoFilter: `A4:AM<lastRow>` with a `notEqual " "` filter on column B.
- No conditional formatting, no data validation lists, no macros.

## 3. Columns

| Col | Width | Hidden | Row 4 header | Filled data (rows 5+) |
|---|---|---|---|---|
| A | 6 | | ردیف | row number (number) |
| B | 32.29 | | نام و نام خانوادگی | member full name |
| C | 15.29 | **yes** | کد ملی | national code as text (keeps leading zeros), or empty |
| D | 8 | | سایز | size text, or empty |
| E | 11.29 | | سال تولد | birth year (number), or empty |
| F–AD (25 cols) | 4 | | one session date per column, e.g. `1405/08/02` | `ح` present, `غ` absent, or empty when not expected |
| AE | 7.29 | | مجموع حضور | formula `COUNTIF(Fn:ADn,"ح")` + cached value |
| AF | 7.29 (style 48) | | درصد حضور | formula `AEn/$AG$1` + cached value, `0%` number format; empty if no session was held |
| AG | default | outside print area | رده سنی | member age group |
| AH | 9.14 (style 23) | outside print area | منتخب | `منتخب` when selected, otherwise empty |
| AI | default | outside print area | سال ورود | entry year (number), or empty |
| AJ–AK | 8.86 | outside print area | | |

Column widths are unchanged from the source form.

## 4. Rows and merges

| Row | Height | Content |
|---|---|---|
| 1 | 28.5 | `A1:AF1` merged: `لیست حضور و غیاب در سال <year>` (style 60). **`AG1`** (style 49, yellow fill) holds the number of held sessions — the percentage denominator. `AI1` is the label «تعداد جلسات تشکیل شده». Both are outside the print area. |
| 2 | 37.5 | `B2` «رشته: …»; `D2:F2` «پایگاه: …»; `I2:N2` «ساعت: …»; `Q2:S2` «رده سنی:»; `T2:X2` age-group value (style 64, yellow fill, red font) or empty; `Z2:AD2` «ماه: …». |
| 3 | 20.25 | `A3` «مشخصات ورزشکاران» (styled banner); `F3:AF3` merged «تاریخ». |
| 4 | 47.25 | Header row. A4/B4 bold; A4 rotated 90°. `F4:AF4` bold, rotated 90°, themed fill, thin borders. Session date headers live in `F4:AD4`. |
| 5+ | 21 | Data rows: one per report member. |

Merges (7): `A1:AF1`, `D2:F2`, `I2:N2`, `Q2:S2`, `T2:X2`, `Z2:AD2`, `F3:AF3`.

Fonts referenced by `styles.xml`: **B Titr, B Nazanin, B Zar, Tahoma, Calibri**. They are not embedded; Excel substitutes fonts that are not installed on the viewing machine.

## 5. Session columns

- One column = **one held session**, headed with its full Jalali date `YYYY/MM/DD` using Latin digits, ordered left to right by date.
- Non-class days and closed days get **no column**. Extra sessions do get a column.
- Unused slots keep the placeholder `YYYY/MM/` and empty cells.
- 25 slots exist (`F`–`AD`). If a month has more held sessions, the exporter refuses with `FormCapacityException` (surfaced as a Persian message naming both numbers) instead of truncating the report.

## 6. Marks

- `ح` = present.
- `غ` = expected member who was not present.
- Empty = the member was not expected on that day (for example, joined later or left earlier).
- Closed, non-class, and no-schedule days have no column, so they never produce marks or absences. Taps recorded on such days remain in app history as presence outside sessions.

## 7. Totals and percentage

- `AE = COUNTIF(Fn:ADn,"ح")` — number of sessions present.
- `AF = AEn/$AG$1` — present ÷ sessions held for the whole month (the same denominator for every member); `AG1` = held sessions.
- Both formula cells carry correct cached values so viewers that do not recalculate show the right numbers. When `AG1 = 0`, `AF` is left empty (no `#DIV/0!`).
- There is no absence column, totals row, or signature row in the form.

## 8. Header fields: app source

| Template field | App source |
|---|---|
| A1 year | report month year |
| B2 رشته (sport) | profile form header sport, or the most common non-empty member sport, or empty |
| D2 پایگاه (base/venue) | profile form header base name, or the profile name |
| I2 ساعت (hours) | profile form header class hours (free text), or empty |
| T2 رده سنی (age group) | profile form header age group, or empty |
| Z2 ماه (month) | Jalali month name |
| C کد ملی | member national code (hidden column) |
| D سایز | member size (optional) |
| E سال تولد | member birth year (optional, Jalali year) |
| AG رده سنی | member age group |
| AH منتخب | «منتخب» if the member is flagged as selected |
| AI سال ورود | member entry year (optional) |

## 9. Export pipeline

At export time the app fills cells into the sheet XML, generates data rows, expands the AutoFilter, dimension, print area, and filter ranges to the last data row, renames the sheet to the month number, and leaves styles, theme, merges, column widths, and print setup intact. A and AE/AF are written as values plus cached formula results. Output is deterministic: identical reports produce byte-identical files (fixed zip timestamps and no volatile metadata).

### Deliberate deviations from the source form

| Cell / part | Source form | Export | Reason |
|---|---|---|---|
| A (row number) | `AGGREGATE(...)` formula | number value | The export has no hidden rows, so the value is identical and needs no recalculation. |
| B, C, E, AG–AI | formulas into a separate roster sheet | values | The roster sheet is not shipped. |
| C (national code) | number | text | Keeps leading zeros; column stays hidden. |
| AH (selected) | free text | «منتخب» or empty | The app stores a yes/no flag. |
| AF when no session held | division by `AG1` | empty cell | Avoids a division error. |
| Unused session slots | hand-made style variations | style 9 | One consistent bordered empty cell. |
| Data validation lists | age-group lookup lists | removed | The lookup sheet is not shipped. |
| Sheet name | fixed | month number `1`…`12` | Keeps exports per month unambiguous. |
| More than 25 sessions | impossible in the form | export refused with a Persian message | Silently dropping sessions would falsify the report. |
| Shared strings | used | inline strings | Simpler, valid OOXML, no visual difference. |
| Images/drawings | logos | removed | The public template is unbranded and contains no images or drawings. |

## 10. Two export modes

| Mode | Enum | File name | Session cells `F..AD` | `AE` / `AF` | Enabled when |
|---|---|---|---|---|---|
| Filled report | `ExcelExportMode.full` | `Attendance_Report_<profile>_<YYYY_MM>.xlsx` | `ح` / `غ` / empty for every member | formulas + cached totals/percent | the month has at least one report item |
| Blank form | `ExcelExportMode.blank` | `Attendance_BlankForm_<profile>_<YYYY_MM>.xlsx` | empty for every member | formulas kept, cached `0`; `AF` empty when `AG1 = 0` | the report month exists, even with an empty roster |

Both modes share:

- the same sheet name, merges, column widths, row heights, RTL/freeze `A5`, print area/titles, margins, and styles;
- every member of the profile (present, absent, inactive, or otherwise) in the roster; `AG1` always equals the number of held sessions; every data row keeps `AE` and `AF` formulas;
- session columns as held/planned session dates in Jalali `YYYY/MM/DD` (up to 25), with `YYYY/MM/` placeholders for unused slots;
- distinct share subjects, messages, and file names for the two modes;
- midnight settlement: taps from today are not part of the official report until the next local day, so today's held sessions, `AG1`, and marks change only after midnight.

## 11. Verification and proof files

`test/features/reports/excel_export_service_test.dart` verifies:

- **Template asset:** no macros, shared strings, calc chain, images, drawings, VML, or macro-enabled content type; exactly four rows; only the expected generic text values; styles, theme, core properties, and content types kept byte-for-byte in the output.
- **Filled export:** title year, header fields, member rows, `ح`/`غ`/empty marks, per-slot date headers, formulas and cached values, cross-checks against the domain report, and XML escaping (including forbidden XML 1.0 characters).
- **Blank form:** no values or text in `F..AD`; headers, `AG1`, merges, widths, and styles identical to the filled form; formulas with cached `0`; empty roster produces a valid headers-only form; exports are byte-identical across runs and parse with the test-only `excel` reader.
- **Capacity:** a month with more than 25 held sessions raises a capacity error.
- **Service behaviour:** safe file names on Android and Windows, share text, and distinct messages for both modes.

Synthetic samples (no real personal data) are regenerated by setting `NFC_SAMPLES_DIR`:

```powershell
$env:NFC_SAMPLES_DIR = "$env:TEMP\excel_samples"
flutter test --no-pub test/features/reports/excel_export_service_test.dart
```

The eight checked-in samples in `docs/excel_proof/` cover:

| File | Scenario |
|---|---|
| `sample_aban_1405.xlsx` | 13-session month, filled |
| `sample_aban_1405_blank.xlsx` | same month, blank form |
| `sample_closure_and_extra.xlsx` | one closure and one extra session |
| `sample_31_days_farvardin_1406.xlsx` | 31-day month (Farvardin) |
| `sample_30_days_mehr_1405.xlsx` | 30-day month (Mehr) |
| `sample_esfand_1405.xlsx` | Esfand |
| `sample_multi_page_120.xlsx` | 120 members, repeated print titles |
| `sample_empty_roster.xlsx` | headers only |

Opening the workbooks in desktop Microsoft Excel and Google Sheets, and checking the printed preview on a real printer, remains a manual verification item.
