# NFC Attendance

**Offline, privacy-first NFC attendance tracking for clubs and organizations** — a Persian (RTL) Flutter app with a Jalali calendar, monthly reports, and a print-ready Excel export.

[![License: AGPL-3.0-or-later](https://img.shields.io/badge/license-AGPL--3.0--or--later-2563eb.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B.svg?logo=flutter&logoColor=white)](https://flutter.dev)
[![Platform](https://img.shields.io/badge/platform-Android%207%2B-3DDC84.svg?logo=android&logoColor=white)](#requirements)
[![Tests](https://img.shields.io/badge/tests-237%20passing-brightgreen.svg)](#testing)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

**English** · [فارسی](README.fa.md) · [راهنمای کاربر (Persian user guide)](docs/USER_GUIDE_FA.md)

| Dashboard | Scanner | Members | Reports |
|:---:|:---:|:---:|:---:|
| <img src="docs/screens/1_dashboard.png" width="210" alt="Dashboard"> | <img src="docs/screens/2_scanner.png" width="210" alt="NFC scanner"> | <img src="docs/screens/3_users.png" width="210" alt="Members list"> | <img src="docs/screens/4_reports.png" width="210" alt="Monthly reports"> |

Screenshots are rendered from the real widgets with the bundled Vazirmatn font and synthetic data. Regenerate them with `flutter test tool/screenshots/screens_test.dart --update-goldens`.

> **Project status:** `1.0.0` source release, actively maintained. Signed Android releases are published on the repository's Releases page once signing secrets and a version tag are configured; see [`docs/PUBLISHING.md`](docs/PUBLISHING.md) and [`ROADMAP.md`](ROADMAP.md).

## Why NFC Attendance

- **Works completely offline.** No internet permission, no telemetry, no remote accounts. Data leaves the device only when you choose to share an export or a backup.
- **Built around a real club workflow.** Class weekdays, closures, extra sessions, mid-month joiners and leavers are all first-class concepts, not workarounds.
- **Correct by construction.** One pure rules service decides what counts as a session, an absence, and a percentage; the dashboard, history, reports, and Excel export all consume it.
- **Print-ready Excel output.** The monthly export reproduces a formatted, unbranded attendance form with merged headers, RTL layout, A4 landscape print setup, live `COUNTIF` formulas, and a blank-form mode for manual filling.
- **Tested beyond the happy path.** 237 tests cover calendar edges, migrations, a non-destructive backup/restore, a real SQLite file, performance guards, and stress runs with 10,000 consecutive card taps.

## Features

### Attendance

- **NFC check-in** with a serialized start/stop lifecycle, a bounded FIFO scan queue (capacity 100), duplicate suppression, and clear Persian feedback for every outcome: welcome, already registered, unknown card, inactive member, blocked card, wrong profile, or unreadable tag.
- **Independent profiles** — each class or group has its own members, schedule, and reports. A card is only accepted in its own profile.
- **Class schedule per profile** — pick any of Saturday through Friday, optionally set expected sessions per month, hours, coach, and venue. Every schedule change has an effective date, so editing the schedule never rewrites past months.
- **Closures and corrections** — mark any day closed (with an optional reason) and undo it, declare an extra session, add a manual presence, or remove a mistaken presence. Every change is recorded in an audit log.
- **Midnight settlement** — taps made today are stored and shown immediately, but become part of the official report and the Excel export from the next local day. This keeps one consistent denominator and prevents today from producing absences before the day has ended.
- **Jalali monthly reports** — sessions held, planned, closed, extra, remaining, roster with per-member counts and percentages, plus warnings when the schedule and the expected-session count disagree.

### Excel export

- **Filled report** — every member of the profile with `ح` (present), `غ` (expected but absent), or an empty cell (not expected that day), a row number, session dates as column headers, `AE = COUNTIF(Fn:ADn,"ح")`, `AF = AEn/$AG$1`, and `AG1` equal to the number of held sessions.
- **Blank form** — the same headers, dates, roster, and live formulas, with the mark cells left empty for manual completion on paper or in Excel.
- **Sanitized bundled template** — `assets/excel/report_template.xlsx` contains no macros, images, drawings, external links, shared strings, or personal data; only generic labels remain. `tool/sanitize_template.py` documents and reproduces the cleanup, and the test suite asserts that the template stays clean.
- **Faithful layout** — RTL sheet view, frozen rows 1–4, seven merged ranges, original column widths and print setup (A4 landscape, fit to one page wide, repeated title rows), hidden national-code column, and deterministic output bytes.
- **Safe capacity handling** — the form has 25 session columns (`F`–`AD`). If a month has more held sessions, both export modes stop with a clear Persian message that names both numbers instead of silently dropping sessions.
- **Synthetic proof files** — eight sample workbooks live in [`docs/excel_proof/`](docs/excel_proof).

### Members, security, and data

- **Member management** — Persian-aware search and alphabetical sorting (Arabic `ي`/`ك` normalized, ZWNJ ignored), age group, sport, national code with check-digit validation, birth year, size, "selected" flag, deactivation without deleting history, and card assignment by scanning.
- **Offline licensing** — ECDSA P-256 device-bound licenses signed by an owner key. Only the owner's **public** key is in the repository; no private key, keystore, or signing secret is committed.
- **PIN lock** — 6-digit PIN derived with PBKDF2-HMAC-SHA256 (16-byte random salt, 60,000 iterations), constant-time comparison, escalating lockout after five failures (30 seconds up to 1 hour), auto-lock when leaving the app, and lockout state kept in secure storage.
- **Secrets stay out of errors** — raw exceptions are never shown or printed in release builds; the UI shows short Persian messages, and unexpected widget errors render a friendly fallback.
- **Backup and restore** — a versioned JSON backup with an integrity check, validated and restored in a single transaction, and able to restore backups created by older app versions. License keys and device identifiers are not included in backups.
- **Persian RTL interface** — white/emerald Material 3 theme, Vazirmatn font, WCAG AA text contrast (≥ 4.5:1), Persian digits, and no leftover English UI text (verified by a widget test across twelve screens).
- **Narrow permission footprint** — the release manifest requests only `android.permission.NFC`; `android:allowBackup="false"` keeps the database out of Android cloud backups.

## How attendance is counted

The complete rules are in [`docs/ATTENDANCE_RULES.md`](docs/ATTENDANCE_RULES.md). The essentials:

1. A **day** is the local calendar day of the tap, stored as Gregorian `YYYY-MM-DD`; Jalali dates are used only for display and reports.
2. A schedule version maps each day to **class day held**, **extra session**, **closed**, **not a class day**, or **no schedule**. Sessions are held class days plus extra sessions.
3. Only **days that have ended** are official sessions. Today and future days are planned.
4. A member is **expected** on a session day when one of their membership periods covers that day. A recorded presence on a session day always counts, even outside a membership period.
5. In Excel: present → `ح`, expected and not present → `غ`, not expected → empty. Closed and non-class days get no column.
6. **Excel percentage** (the form's own formula): `present ÷ sessions held` (`AE/$AG$1`). **In-app member rate**: `present ÷ expected`. When no session has been held, the Excel percentage cell is left empty instead of showing a division error.
7. Closed, non-class, and no-schedule days never create absences. Taps on those days stay in history as "presence outside session" and count toward no total.

## Requirements

- **Flutter 3.50.1 stable** (Dart 3.14 is bundled) — dependencies are locked in `pubspec.lock`.
- **JDK 17** and the Android SDK (Platform 36, current build-tools and NDK) for Android builds.
- **Android 7.0 (API 24) or newer** on a device with NFC hardware for real check-ins.

The repository targets Android only. The unfinished iOS scaffolding was removed; the NFC and sharing layers are abstracted, but iOS has not been built or verified.

## Getting started

```bash
git clone <your-fork-url> nfc_attendance
cd nfc_attendance
flutter pub get

# Run on a connected Android device (NFC hardware needed for real check-ins)
flutter run

# Static analysis — expected: No issues found
flutter analyze --no-pub

# Full test suite — expected: all tests pass
flutter test --no-pub --reporter compact --timeout 180s
```

Regenerate the Excel samples and screenshots when needed:

```bash
# Synthetic Excel samples (run in PowerShell; use export VAR=... on Unix shells)
$env:NFC_SAMPLES_DIR = "$env:TEMP\excel_samples"
flutter test --no-pub test/features/reports/excel_export_service_test.dart

# Screenshots under docs/screens/
flutter test tool/screenshots/screens_test.dart --update-goldens
```

## Releases

- **Source:** every commit on `main` passes analysis and the 237-test suite in CI.
- **Android builds:** signed split APKs and the AAB are produced by `.github/workflows/android_release.yml` after the maintainer adds the four signing secrets and pushes a `v*` tag. The workflow uploads checksummed artifacts and opens a draft GitHub release for review.
- **No signing secrets are stored in the repository.** Until a signed release is published, follow [`docs/RELEASE_BUILD_FA.md`](docs/RELEASE_BUILD_FA.md) to build locally.

See [`docs/PUBLISHING.md`](docs/PUBLISHING.md) for the full release and launch checklist.

## Testing

- **237 tests pass** and `flutter analyze --no-pub` reports no issues (Flutter 3.50.1, Dart 3.14, Windows).
- Unit, widget, database, and integration suites cover attendance rules, schedule versions, reports, Excel structure and cells, backups, licensing, auth, and migrations.
- Stress suites exercise 1,000 mixed taps from the full NFC path, a burst of 1,000 simultaneous taps, 1,000 distinct cards on the real scanner screen, and 10,000 consecutive taps across 2,500 members.
- Performance guards run against a file-backed SQLite database with 500 members and 50,000 attendance records.
- GitHub Actions runs analysis and the full suite on every push and pull request (`.github/workflows/ci.yml`).

See [`docs/TESTING.md`](docs/TESTING.md) for test layout, coverage, performance notes, and how to reproduce the samples.

## Project structure

| Path | Purpose |
|---|---|
| `lib/core/` | Drift database and tables, theme and colors, router, constants, Persian formatting, collation, national-code and card-UID utilities, error types |
| `lib/features/attendance/` | Pure rules engine (`domain/rules/`), NFC manager and scan queue, check-in use case, dashboard, scanner, history |
| `lib/features/reports/` | Monthly report model, Excel export service, template-filling writer, reports UI |
| `lib/features/schedule/` | Versioned class schedules, closures, extra sessions, day calendar and day detail, audit log |
| `lib/features/users/` | Member list, member detail/form, repository, use cases, month card |
| `lib/features/profiles/` | Independent profiles and the active-profile selector |
| `lib/features/auth/` | PIN setup/login/change, auto-lock, secure auth storage |
| `lib/features/backup/` | JSON backup payload, validation, restore transaction, backup screen |
| `lib/features/license/` | Offline license models, crypto, activation, owner unlock and owner panel |
| `lib/features/settings/` | App settings storage and settings screen |
| `lib/shared/widgets/` | Shared visual widgets (stat cards, counters, animated entrance, empty states) |
| `assets/excel/report_template.xlsx` | Sanitized, unbranded monthly form template |
| `assets/fonts/` | Vazirmatn font files and `OFL.txt` |
| `test/` | Unit, widget, integration, performance, and stress tests plus fixtures |
| `tool/` | Template sanitizer, owner-key generator, screenshot renderer |
| `docs/` | Architecture, testing, attendance rules, Excel map, security notes, Persian user and release guides, samples, screenshots |

More detail: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Self-hosting and licensing

The offline license gate is part of the application:

- A device shows an enrollment code; the owner unlocks the owner panel with the owner **private** key and generates a device-bound license.
- The app embeds only the owner **public** key (`lib/features/license/license_config.dart`). The matching private key is held by the copyright holder and is not in this repository.
- If you deploy your own fork, generate a fresh key pair and replace the public key constant:

  ```bash
  dart run tool/generate_license_owner_key.dart /secure/offline/owner-key.txt
  ```

  Keep the private key offline. Never commit it, paste it into an issue, or ship it in an app binary.

## Privacy and security

- No analytics, crash reporting, ads, or network calls. The only Android permission is NFC.
- Attendance and member data live in an app-private SQLite database (`nfc_attendance.sqlite`).
- National codes are validated, masked in the UI, excluded from audit logs, and written only to the hidden column of the Excel form; backups contain them, and the backup UI warns before sharing.
- Export and backup files leave the device only through the system share sheet or a file you choose.
- Report vulnerabilities privately as described in [`SECURITY.md`](SECURITY.md). Design decisions and residual risks are documented in [`docs/SECURITY_NOTES.md`](docs/SECURITY_NOTES.md).

## Known limitations

- **Android only** in this release; iOS is not supported.
- **No background NFC scanning** — the app must be open on the scanner screen; tapping while it is in the background is out of scope.
- **UID-only identification** — an NFC UID proves which tag was presented, not who holds it; tags can be cloned. For higher assurance, use cards that also support secure elements in a future integration.
- **Device clock is trusted** — the app reads the local clock for day keys. Clock corrections are supported through retroactive editing; license checks include limited clock-rollback detection.
- **25 session columns** — months with more held sessions cannot be represented by the bundled form; export stops with a clear error.
- **Manual verification still required on real hardware** — installing a signed release build, real NFC cards, opening the workbooks in desktop Microsoft Excel and Google Sheets, printer preview, and restoring backups from Downloads/Drive are listed in [`docs/TEST_REPORT_FA.md`](docs/TEST_REPORT_FA.md).

## Documentation

| Document | Language | Contents |
|---|---|---|
| [`README.fa.md`](README.fa.md) | فارسی | Persian README |
| [`docs/USER_GUIDE_FA.md`](docs/USER_GUIDE_FA.md) | فارسی | End-user guide |
| [`docs/RELEASE_BUILD_FA.md`](docs/RELEASE_BUILD_FA.md) | فارسی | Signing and building APK/AAB, CI release workflow |
| [`docs/TEST_REPORT_FA.md`](docs/TEST_REPORT_FA.md) | فارسی | Test results, coverage, manual verification checklist |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | English | Layers, data model, key flows, design decisions |
| [`docs/TESTING.md`](docs/TESTING.md) | English | Test suites, coverage, performance, samples, CI |
| [`docs/ATTENDANCE_RULES.md`](docs/ATTENDANCE_RULES.md) | English | Authoritative attendance and reporting rules |
| [`docs/EXCEL_TEMPLATE_MAP.md`](docs/EXCEL_TEMPLATE_MAP.md) | English | Template layout, filled/blank modes, deviations |
| [`docs/SECURITY_NOTES.md`](docs/SECURITY_NOTES.md) | English | Threat model, sensitive data handling, residual risks |
| [`ROADMAP.md`](ROADMAP.md) | English | Near-term and later plans, non-goals, how to help |
| [`PRIVACY.md`](PRIVACY.md) | English | Privacy policy (offline data handling) |
| [`docs/PRIVACY_FA.md`](docs/PRIVACY_FA.md) | فارسی | سیاست حریم خصوصی فارسی |
| [`docs/PUBLISHING.md`](docs/PUBLISHING.md) | English | GitHub publishing, release, adoption, and OSS program checklist |
| [`CHANGELOG.md`](CHANGELOG.md) | English | Release history |
| [`NOTICE`](NOTICE) | English | Copyright and third-party notices |

## Contributing

Contributions are welcome. Read [`CONTRIBUTING.md`](CONTRIBUTING.md) and the [`Code of Conduct`](CODE_OF_CONDUCT.md) before opening an issue or pull request. Never include real member data, card UIDs, backups, or keys in issues, tests, or fixtures.

## License

Copyright (C) 2026 Mahan Soleimani.

This project is licensed under the **GNU Affero General Public License v3.0 or later** (`AGPL-3.0-or-later`). See [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).

You are free to use, study, share, and modify the software under the AGPL terms. If you modify it and make it available to users over a network, or distribute it (including in an app), you must provide the corresponding source code under the same license. For proprietary or closed-source commercial use, a separate commercial license is available from the copyright holder — contact the maintainer via Eitaa ([@SnakeOfPython](https://eitaa.com/SnakeOfPython)) or open an issue to discuss terms.

Third-party components keep their own licenses: the Vazirmatn font is under the SIL Open Font License 1.1 (`assets/fonts/OFL.txt`), and Dart/Flutter packages are under the licenses listed on pub.dev.
