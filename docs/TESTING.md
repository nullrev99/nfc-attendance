# Testing

This document describes the test suites, how to run them, what is measured, and what still needs manual verification on real hardware.

## 1. Environment

The checked-in numbers were produced with:

| Component | Version |
|---|---|
| Flutter | 3.50.1 stable |
| Dart | 3.14.0 |
| Operating system | Windows (PowerShell); CI runs on Ubuntu with `libsqlite3-dev` |
| Database in tests | `sqlite3` package with in-memory and temporary file-backed databases |

Android SDK builds, real NFC hardware, desktop Microsoft Excel, and a physical printer are not part of the automated environment.

## 2. Running the suite

```bash
flutter pub get

# Static analysis — expected: No issues found
flutter analyze --no-pub

# All tests
flutter test --no-pub --reporter compact --timeout 180s

# Line coverage (writes coverage/lcov.info)
flutter test --no-pub --coverage --reporter compact --timeout 180s
```

On Linux, install SQLite development headers before running tests (`sudo apt-get install -y libsqlite3-dev`). The GitHub Actions workflow does this automatically.

Runs are isolated: tests that need a database create a temporary or in-memory one, and stress/performance tests clean up their temporary directories.

## 3. Current results

- `flutter analyze --no-pub`: **No issues found**.
- `flutter test --no-pub`: **237 tests passed, 0 failed**.
- The performance tests print their measurements (`PERF …` / `STRESS …`) to the log for inspection.

### Line coverage (latest `--coverage` run)

| Scope | Lines hit / total | Coverage |
|---|---|---|
| Pure attendance rules (`lib/features/attendance/domain/rules/`) | 173 / 173 | **100.0%** |
| Attendance domain layer (`lib/features/attendance/domain/`) | 243 / 243 | **100.0%** |
| Report/Excel data layer (`lib/features/reports/data/`) | 198 / 214 | 92.5% |
| Backup data layer (`lib/features/backup/data/`, incl. generated payload code) | 820 / 860 | 95.3% |
| Schedule feature (`lib/features/schedule/`) | 1015 / 1200 | 84.6% |
| Users feature (`lib/features/users/`) | 685 / 958 | 71.5% |
| Auth feature (`lib/features/auth/`) | 315 / 544 | 57.9% |
| License feature (`lib/features/license/`) | 465 / 782 | 59.5% |
| Core (`lib/core/`, incl. generated Drift code) | 1333 / 3986 | 33.4% |
| **All of `lib/`** | **6831 / 11118** | **61.4%** |
| **All of `lib/` excluding generated `.g.dart`** | **5659 / 7464** | **75.8%** |

Dart's coverage tool does not report branch coverage; instead every rule branch has a named test (see `test/features/attendance/rules/attendance_rules_test.dart`). The generated Drift file (`app_database.g.dart`) is large and mostly boilerplate, which is why the raw total is lower than the hand-written coverage.

## 4. Test layout

| Path | What it covers |
|---|---|
| `test/core/app_colors_test.dart` | WCAG AA contrast (≥ 4.5:1) for text and status colors on white, background, and soft surfaces |
| `test/core/app_database_migration_test.dart` | v1→v2→v3 database upgrades preserve existing rows and settings |
| `test/core/schema_v3_migration_test.dart` | Full v2 fixture upgrade to v3: new tables, profile scoping, membership periods, schedule defaults, audit log |
| `test/core/card_uid_test.dart` | UID normalization, validation, and formatting |
| `test/core/national_code_test.dart` | Iranian national-code validation, check digit, Persian/Arabic digit input, masking |
| `test/core/persian_collation_test.dart` | Persian alphabet ordering, Arabic `ي`/`ك` normalization, ZWNJ-insensitive search |
| `test/core/user_message_test.dart` | Failures map to short Persian user messages without raw details |
| `test/core/no_english_leak_test.dart` | Twelve real screens rendered at 360 dp with real fonts and data contain no Latin letters or English digits (allow-listed tokens only: NFC, JSON, xlsx, card UIDs) |
| `test/features/attendance/rules/attendance_rules_test.dart` | Day keys, weekday conversion against 800 consecutive days, every day classification, schedule versioning, membership boundaries, marks, totals, percentages, warnings, and `buildDayView` |
| `test/features/attendance/check_in_use_case_test.dart` | Check-in outcomes: success, duplicate, unknown, inactive, wrong profile, blocked card |
| `test/features/attendance/nfc_scan_queue_test.dart` | FIFO ordering, bounded capacity, duplicate suppression, disposal, error events |
| `test/features/attendance/nfc_manager_service_test.dart` | Serialized start/stop, lifecycle races, reader errors, availability changes |
| `test/features/attendance/regression_fixes_test.dart` | Regression coverage for previously fixed attendance defects |
| `test/features/auth/auth_controller_test.dart` | PIN setup, unlock, wrong PIN counting, escalating lockout, change PIN, auto-lock state |
| `test/features/backup/json_backup_service_test.dart` | Backup creation/integrity check, restore transactionality, format-1/schema-2 compatibility, excluded secrets, national-code validation |
| `test/features/backup/backup_screen_test.dart` | Backup screen states and user messages |
| `test/features/license/offline_license_repository_test.dart` | Enrollment, license activation, device binding, expiry, invalid signatures, clock rollback, owner unlock |
| `test/features/license/license_access_guard_test.dart` | Route/access gating by license status |
| `test/features/profiles/profiles_repository_test.dart`, `profiles_screen_test.dart` | Profile CRUD, active profile selection, validation, UI states |
| `test/features/reports/monthly_report_test.dart` | Fixture month (13 sessions), closures, extra sessions, mid-month changes, no-schedule state; daily view equals report for every member/day |
| `test/features/reports/report_pipeline_test.dart` | Database → repository → rules → report → Excel integration, including midnight settlement of today's taps and manual corrections |
| `test/features/reports/excel_export_service_test.dart` | Template cleanliness, filled and blank exports, cell-by-cell and structural checks, formulas/cached values, capacity error, deterministic bytes, file naming, share text |
| `test/features/reports/report_widgets_test.dart` | Report summary/warning/empty-state widgets at 1.3× text scale |
| `test/features/schedule/class_day_repository_test.dart` | Schedule versioning, closures, extra sessions, manual presence, audit log, period inputs loading |
| `test/features/schedule/schedule_widgets_test.dart` | Schedule settings, calendar, day detail, and action dialogs |
| `test/features/users/*_test.dart` | Member CRUD, Persian search/sorting, card assignment, details validation, member month card, user list and form |
| `test/performance/performance_test.dart` | Performance regression guards on a file-backed SQLite database with 500 members and 50,000 records |
| `test/stress/nfc_1000_taps_test.dart` | 1,000 mixed taps (duplicate, unknown, inactive, unreadable) and a 1,000-tap burst through the full NFC path; counts checked against an independent model |
| `test/stress/nfc_10000_taps_test.dart` | 10,000 consecutive taps across 2,500 members followed by Excel export |
| `test/stress/scanner_screen_1000_taps_test.dart` | 1,000 distinct cards on the real scanner screen |
| `test/widget_test.dart` | App-level widget smoke tests |
| `test/support/` | Shared fixtures (synthetic Aban 1405 month), fake NFC platform, real-font loader, schema fixtures |

All fixtures use synthetic names and data. No real member information is checked in.

## 5. Performance and stress notes

The product targets are checked manually on real hardware and guarded in the test VM with intentionally looser limits so the suite does not flake on a busy laptop or a shared CI runner:

| Flow (500 members, 50,000 records unless noted) | Product target | Latest measurement | Regression guard in test |
|---|---|---|---|
| Known-card check-in (median / worst of 30) | < 500 ms | 3.95 ms / 16.87 ms | worst < 2,000 ms |
| 30 rapid taps through the queue | zero lost, zero duplicated | 30/30, 121 ms total | correctness only |
| Monthly report load + compute | < 300 ms | 235 ms | < 1,000 ms |
| Excel build for 500 members | < 2 s | 248 ms (82,201 bytes) | < 5,000 ms |
| First dashboard value | < 300 ms | 32 ms | < 1,000 ms |

Stress runs in the same session:

| Scenario | Result |
|---|---|
| 1,000 mixed taps through NFC → queue → SQLite | 2,588 ms total; median 1.98 ms, worst 41.45 ms; present 271, already 540, debounced 52, unknown 68, inactive 32, unreadable 37; no lost or duplicated taps |
| 1,000-tap simultaneous burst | 101 queued and processed, 899 refused with queue-full; no silent drops |
| 10,000 taps across 2,500 members | 16,150 ms; 2,379 present, 71 absent; Excel build 355 ms (344,878 bytes) |
| Scanner screen, 1,000 distinct cards | 34,085 ms wall time; 1,000 rows, 1,000 members registered, no UI exceptions |

Numbers vary with CPU load and disk speed. They come from the Dart test VM, not a phone; cold start and real-device timing remain on the manual checklist.

## 6. Regenerating artifacts

### Excel proof samples

```powershell
$env:NFC_SAMPLES_DIR = "$env:TEMP\excel_samples"
flutter test --no-pub test/features/reports/excel_export_service_test.dart
# The test writes <name>.xlsx and <name>_blank.xlsx for each scenario into that directory.
```

The eight samples in `docs/excel_proof/` are produced this way. They are deterministic; only files with those exact names belong in the folder.

### Screenshots

```bash
flutter test tool/screenshots/screens_test.dart --update-goldens
```

This renders the dashboard, scanner, members list, and reports screens at 1080×2340 (device pixel ratio 3) with the bundled Vazirmatn font and synthetic data into `docs/screens/`.

## 7. Continuous integration

`.github/workflows/ci.yml` runs on pushes to `main`, pull requests, and manual dispatch:

1. Checkout, JDK 17, Flutter 3.50.1 (stable).
2. Install `libsqlite3-dev`.
3. `flutter pub get`.
4. `flutter analyze --no-pub`.
5. `flutter test --no-pub --reporter compact --timeout 180s`.

`.github/workflows/android_release.yml` runs on version tags (`v*`) and manual dispatch. It runs analysis and tests, requires four repository secrets for release signing (`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`), writes `android/key.properties` on the runner, builds split APKs and an AAB, generates `SHA256SUMS.txt`, uploads them as workflow artifacts, and creates a draft GitHub release for `v*` tags. It never falls back to debug signing in CI. See [RELEASE_BUILD_FA.md](RELEASE_BUILD_FA.md) and [PUBLISHING.md](PUBLISHING.md).

## 8. Manual verification checklist

The following cannot be proven in this environment and must be done on real hardware. The full checklist is in [TEST_REPORT_FA.md](TEST_REPORT_FA.md):

- build and install a release APK signed with a real keystore;
- tap 30 real NFC cards, duplicate taps, NFC off/on mid-scan, background/foreground cycles;
- open both Excel modes in desktop Microsoft Excel and Google Sheets (no repair prompt, print preview A4 landscape, repeated titles, formulas);
- share exports and backups through messaging/file apps;
- create a backup, reinstall the app, restore from Downloads/Drive;
- check readability under indoor lighting and at 1.3× text scale.
