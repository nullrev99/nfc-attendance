# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-18

Initial public source release.

### Added

- **Offline NFC attendance app for Android** with a Persian (RTL) interface, Jalali calendar, and Vazirmatn font.
- **Independent profiles** with their own members, card assignments, schedules, and reports.
- **NFC check-in path:** serialized NFC session lifecycle, bounded FIFO scan queue (capacity 100), duplicate suppression, and clear Persian feedback for each outcome.
- **Versioned class schedules:** Saturday–Friday weekday selection, expected sessions per month, effective dates, and validation warnings; editing a schedule never rewrites earlier months.
- **Closures and corrections:** mark any day closed and undo it, declare extra sessions, add manual attendance without borrowing a card, remove mistaken attendance, and review every change in the audit log.
- **Midnight settlement:** today's taps are stored and displayed immediately and become official in reports from the next local day.
- **Pure attendance rules engine** (`AttendanceRules`, `DayKey`, `PersianWeekday`) as the single source of truth for session classification, expected members, marks, totals, and percentages.
- **Jalali monthly reports** with session summaries, member rows, expected vs. held warnings, and member detail/history screens.
- **Excel export in two modes** — filled report (`ح`/`غ`/empty, live `COUNTIF` and percent formulas, cached values) and blank form — built from a sanitized, unbranded template with RTL layout, merged headers, frozen header rows, hidden national-code column, A4 landscape print setup, repeated title rows, deterministic bytes, and a clear error when a month exceeds the 25 session columns.
- **Sanitized Excel template** (`assets/excel/report_template.xlsx`) with no macros, images, drawings, VML, external links, shared strings, or personal data, plus the reproducible `tool/sanitize_template.py` validator/sanitizer.
- **Member management:** Persian-aware search and collation, age group, sport, national code with check-digit validation, birth year, size, selected flag, entry year, deactivation without history loss, card assignment by scanning, and membership periods.
- **Security:** 6-digit PIN with PBKDF2-HMAC-SHA256 (random salt, 60,000 iterations, constant-time comparison), escalating lockout after five failures (30 seconds to 1 hour), 30-second background auto-lock, weak-PIN rejection, secure storage, and release error guards that never display or log raw exceptions.
- **Offline license system:** ECDSA P-256 device-bound licenses, Android Keystore-backed device identity, enrollment codes, owner unlock with the owner private key, and an owner panel to issue licenses. Only the owner public key is in the repository.
- **Backup and restore:** versioned JSON backups with integrity checks, validation before restore, single-transaction restore, backward compatibility with older backup formats, and exclusion of license/device secrets.
- **Large deterministic test suite** with **237 passing tests**, including database migrations, widget and integration tests, 100% line coverage of the attendance domain layer, a screenshot loader with the real font, and a Persian no-English-leak test across twelve screens.
- **Stress and performance coverage:** 10,000 consecutive taps across 2,500 members, 1,000 mixed taps and a 1,000-tap burst through the full NFC path, 1,000 cards on the scanner screen, and file-backed SQLite performance guards for 500 members / 50,000 records.
- **Open-source infrastructure:** GNU AGPL-3.0-or-later license, third-party notices (`NOTICE`, `assets/fonts/OFL.txt`), GitHub Actions CI on Linux, signed Android release workflow, Dependabot, issue templates, and pull request template.
- **Documentation:** English README plus Persian (`README.fa.md`), architecture, testing, attendance rules, Excel template map, security notes, Persian user guide, Persian release build guide, Persian test report, changelog, contributing guide, security policy, and code of conduct.
- **Launch and governance package:** [`ROADMAP.md`](ROADMAP.md), English and Persian privacy policies (`PRIVACY.md`, `docs/PRIVACY_FA.md`), `docs/PUBLISHING.md` (GitHub settings, signed release, adoption plan, and OSS program checklist), and a 1280×640 social preview (`docs/social_preview.png`). The release workflow now writes SHA-256 checksums and creates a draft GitHub release for version tags.

### Changed

- Removed all organization-specific branding from the app, Android identifiers, default organization name (`سازمان من`), generic Excel title, tests, screenshots, and documentation.
- Android `namespace` and `applicationId` set to `app.nfcattendance.mobile`; Kotlin `MainActivity` moved to the matching package; app label set to «سامانه حضور و غیاب».
- Rebuilt `assets/excel/report_template.xlsx` without images, drawings, or client header values; generic title «لیست حضور و غیاب در سال …» is written at export time.
- Removed the unfinished, unverified iOS scaffolding; the repository targets Android only.
- Performance tests now print product measurements and assert CI-safe regression bounds instead of tight machine-specific limits.
- Public documentation is English-first with Persian user and release documentation; internal phase and audit documents were removed from the public tree.

### Security

- No private keys, keystores, passwords, or real personal data are present in the repository.
- Backups exclude license key, expiry date, and device id; restoring an older backup keeps the device's current values.
- Release signing secrets are required by the GitHub release workflow; no debug fallback is allowed in CI.

### Known limitations

- Android 7.0+ only; no iOS build.
- Foreground-only NFC scanning.
- UID-only card identification (tags can be cloned).
- Local device clock is trusted for day keys.
- Form capacity is 25 session columns per month.
- Database is not encrypted at rest (app sandbox, PIN gate, and disabled Android backup are the protections).
- Real-device NFC, desktop Excel/Google Sheets opening, printer preview, signed APK installation, and backup restore from Downloads/Drive still require manual verification as listed in `docs/TEST_REPORT_FA.md`.
