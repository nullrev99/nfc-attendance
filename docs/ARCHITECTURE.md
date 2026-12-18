# Architecture

NFC Attendance is a single-application Flutter project for Android. It is offline-first: the SQLite database on the device is the only source of truth, and data leaves the device only through user-initiated Excel exports or JSON backups.

## 1. Design principles

1. **One rules engine.** Every session, absence, and percentage is computed by the pure service in `lib/features/attendance/domain/rules/`. The dashboard, history, reports, and Excel export call it; no other code recomputes those values with its own arithmetic.
2. **Pure domain, explicit time.** The rules engine has no clock and performs no I/O. Callers pass `today`, which makes results deterministic and testable.
3. **History is immutable by default.** Deactivation replaces deletion. Schedule changes carry an effective date. Corrections are recorded as explicit day overrides and manual presences, and every correction is written to an audit log.
4. **Template-driven Excel.** The export copies a sanitized template and replaces values instead of generating formatting from code, so the form stays faithful to the original layout.
5. **Privacy by default.** No network permission, no telemetry, no analytics, and no secrets in the repository.
6. **Narrow, typed layers.** Presentation widgets depend on domain interfaces and Riverpod providers; data implementations (Drift, platform channels, file I/O) sit behind those interfaces.

## 2. Layers and directory map

```
lib/
├── main.dart                      App bootstrap, error guards, ProviderScope
├── core/
│   ├── constants/                 App-wide constants (name, defaults, limits)
│   ├── database/                  Drift AppDatabase, tables, migrations, providers
│   ├── errors/                    Failure hierarchy, Result, guarded execution, user messages
│   ├── router/                    go_router configuration and access redirect
│   ├── theme/                     Colors (WCAG-checked) and Material 3 theme
│   └── utils/                     CardUid, NationalCode, PersianCollation, PersianFormat, DateX
├── features/
│   ├── attendance/
│   │   ├── domain/rules/          AttendanceRules, DayKey, PersianWeekday (pure)
│   │   ├── domain/                Entities, repository interface, NFC service interface,
│   │   │                          scan queue, check-in use case
│   │   ├── data/                  Drift repository, nfc_manager adapter, platform abstraction
│   │   └── presentation/          Dashboard, scanner, attendance history
│   ├── schedule/                  Schedule versions, overrides, day calendar/detail, audit log
│   ├── reports/                   MonthlyReport, Excel export service, reports screen
│   ├── users/                     Members list/detail/form, repository, use cases
│   ├── profiles/                  Independent profiles
│   ├── auth/                      PIN setup/login/change, auto-lock, secure storage
│   ├── backup/                    JSON backup/restore, validation, backup screen
│   ├── license/                   Offline device-bound licensing, owner panel
│   └── settings/                  App settings and settings screen
└── shared/widgets/                Reusable UI pieces
```

Each feature follows the same internal split where it earns its keep: `domain/` has no Flutter or database imports, `data/` implements domain interfaces, and `presentation/` holds widgets and Riverpod providers.

## 3. Runtime wiring and navigation

- **Bootstrap (`lib/main.dart`):** `installErrorGuards()` installs error handlers before `runApp`. In debug mode errors reach the console; in release builds raw errors are swallowed, an uncaught async error never closes the app, and `ErrorWidget.builder` renders a short Persian fallback. `ProviderScope` disables Riverpod 3 automatic retries for database reads (retrying a failing query does not fix it and delays the error message).
- **State management:** Riverpod 3. Controllers expose immutable state (for example `AuthState`, `LicenseState`, `DashboardStats`); repositories are provided through `Provider`s; tests override providers with in-memory databases and fake NFC platforms.
- **Routing:** `go_router` with a root navigator and an `IndexedStack` shell of three tabs (dashboard, users, reports). The router's redirect is driven by a `refreshListenable` bridged from auth and license state:
  - license `checking` → splash;
  - license not active and not owner → license activation unless already on a license gate route;
  - auth loading → splash;
  - PIN not configured → setup PIN screen;
  - PIN locked → login screen (with an owner recovery path when in owner mode);
  - unlocked → leaves auth routes; the owner panel is only reachable in owner mode.
- **Localization:** the app is fixed to `fa_IR`, right-to-left, with `GlobalMaterialLocalizations` and bundled Vazirmatn fonts. No runtime language switching.

## 4. Data model (Drift, schema version 3)

The database file is `nfc_attendance.sqlite` in the application documents directory. `PRAGMA foreign_keys = ON` and WAL journaling are enabled in `beforeOpen`.

| Table | Key columns | Notes |
|---|---|---|
| `profiles` | `id`, `name`, `isActive`, `createdAt`, `sport`, `baseName`, `classHours`, `ageGroup` | One row is created on first launch as the default profile. The form header fields (`sport`, `baseName`, `classHours`, `ageGroup`) feed the Excel header. |
| `users` | `id`, `profileId`, `fullName`, `ageGroup`, `sport`, `isActive`, `createdAt`, `nationalCode`, `birthYear`, `size`, `entryYear`, `isSelected` | Members are scoped to a profile. Deactivation sets `isActive = false`; history remains. |
| `nfc_cards` | `id`, `uid`, `userId`, `isActive`, `createdAt` | UIDs are normalized to uppercase hex (4–64 characters) by `CardUid`. |
| `attendance_records` | `id`, `userId`, `profileId`, `cardId`, `checkInTime`, `dateOnly`, `isManualEntry`, `note` | `dateOnly` is the local day key `YYYY-MM-DD`; a unique constraint enforces one record per member per day per profile. |
| `schedule_versions` | `id`, `profileId`, `effectiveFrom`, `weekdaysMask`, `expectedSessions`, `createdAt` | Immutable versions; the latest version with `effectiveFrom ≤ day` applies. The weekday mask is 7 bits, Saturday = bit 0. |
| `day_overrides` | `id`, `profileId`, `day`, `type`, `note`, `createdAt` | Overrides a single day as closed or as an extra session. |
| `membership_periods` | `id`, `userId`, `profileId`, `startDay`, `endDay` | Inclusive `startDay`; `endDay = null` means still a member. |
| `audit_log` | `id`, `at`, `action`, `profileId`, `entity`, `entityId`, `before`, `after` | Records schedule, closure, manual presence, and member mutations with before/after snapshots (never raw national codes). |
| `app_settings` | `key`, `value`, `updatedAt` | Organization name, active profile id, legacy monthly session count, license cache keys. |

### Migrations

- `onCreate` creates all tables, ensures the default profile, and seeds default settings.
- v1 → v2 introduces profiles, profile scoping, manual-entry flags, and notes.
- v2 → v3 introduces schedule versions, day overrides, membership periods, audit log, and the national-code/birth-year/size/entry-year/selected member fields.
- The migration path runs inside Drift's `onUpgrade`, preserves existing rows, and is covered by `test/core/app_database_migration_test.dart` and `test/core/schema_v3_migration_test.dart` against a checked-in schema-v2 fixture.

## 5. Attendance domain

### Pure rules (`lib/features/attendance/domain/rules/`)

- `DayKey` — validated local day key; parsing, Julian/Gregorian arithmetic via UTC midnight, Jalali conversion, and `DayRange.jalaliMonth`.
- `PersianWeekday` — sole conversion from Dart's `weekday` to the Persian week (Saturday = 0 … Friday = 6), tested against `shamsi_date` across 800 consecutive days.
- `AttendanceRules.computePeriod(inputs)` — classifies every day of a range into `classDayHeld`, `extraSession`, `closed`, `notClassDay`, or `noSchedule`; computes each member's `presentCount`, `absentCount`, `notExpectedCount`, `memberRate`, and `markOn(day)`; computes summaries (held, expected, closed, extra, planned/remaining, warnings) and `buildDayView` for the calendar UI.

Full rule semantics are in [ATTENDANCE_RULES.md](ATTENDANCE_RULES.md).

### NFC and check-in

- `NfcService` is the domain interface (`start`, `stop`, `events`), implemented by `NfcManagerService` over `nfc_manager` and a `NfcPlatform` abstraction (so tests can drive the full path without hardware).
- The scanner lifecycle is serialized: concurrent `start`/`stop` calls are chained so a late stop from a previous screen can never close a new session. Foreground-only scanning is intentional; background tag dispatch is out of scope.
- `NfcScanQueue` is a bounded FIFO (capacity 100) with a 1.5-second duplicate window. Bursts beyond capacity are refused with a dedicated outcome instead of being dropped silently, and every processed scan yields a typed event for the UI.
- `CheckInUseCase` resolves a UID to an active card, verifies that the member belongs to the active profile and is active, and records the day key derived from the injected `now`. Outcomes are explicit (`CheckInSuccess`, already registered, unknown card, inactive member, blocked card, profile mismatch).
- `DriftAttendanceRepository.checkInByCardUid` performs the duplicate check and insert transactionally; the unique index is the final guard against races.

### Membership expectations

- When a member is created, a membership period starting on that day (or the supplied start day) is opened. Deactivation closes the period at the last active day.
- A member is expected on a session day when a membership period covers it. A recorded presence on a session day always counts as present.
- If a member is reactivated, a new period begins; the intervening gap stays not-expected.

### Closures, extra sessions, and corrections

- `DriftClassDayRepository` manages schedule versions, day overrides, manual attendance, and the audit log. Every mutation writes an audit entry in the same transaction.
- Manual presence for a member without a card is allowed without borrowing a card; the record has `isManualEntry = true` and a note.
- Removing a mistaken presence deletes only that day's record and is audited.

## 6. Reports and Excel pipeline

1. **Load inputs:** `DriftClassDayRepository.loadPeriodInputs(profileId, range)` reads schedule versions, overrides, roster, membership periods, and presences inside one transaction, sorts the roster with `PersianCollation.compare` and user id tie-breaker, and returns immutable `PeriodInputs`.
2. **Compute report:** `MonthlyReport.build(month, inputs, today)` calls `AttendanceRules.computePeriod` once and projects the result into `MonthlyReportItem`s, session days, held sessions, and header fields. The same `today` boundary means today's taps are stored but only become official from the next local day.
3. **Render Excel:** `FormTemplateWriter.write(report, templateBytes, blankForm: …)` copies the template archive, rewrites the sheet XML with inline strings, numeric cells, data rows, date headers, formulas, and cached values, expands the AutoFilter/dimension/print area, and renames the sheet to the month number. It is pure and deterministic.
4. **Export and share:** `ExcelExportServiceImpl.exportAndShare` loads the template asset, runs the writer in `Isolate.run` so the UI never blocks, writes to `<name>.xlsx.part` and renames it into the documents directory, then opens the system share sheet. `FormCapacityException` is mapped to a Persian message naming the held sessions and the 25-column limit. Details of the template and both modes are in [EXCEL_TEMPLATE_MAP.md](EXCEL_TEMPLATE_MAP.md).

## 7. Auth, license, and backup

### Auth

- `PinHasher` derives the PIN hash with PBKDF2-HMAC-SHA256 (`crypto`/`pointycastle`): 16-byte random salt from `Random.secure()`, 60,000 iterations, constant-time comparison. Hashing runs off the UI thread.
- `AuthController` exposes `needsSetup`, `locked`, `unlocked`, tracks failed attempts, and enforces escalating lockout (5 failures → 30 s, doubling up to 1 hour). Lockout state and PIN hash live in `flutter_secure_storage`.
- `AutoLockWatcher` observes app lifecycle transitions and locks the session when the app has been in the background for at least 30 seconds (`AuthPolicy.autoLockGrace`).
- A weak-PIN check rejects repeated digits and ascending/descending sequences at setup time.
- Changing the PIN requires the old PIN. Owner recovery allows resetting a forgotten PIN after unlocking owner mode with the owner key.

### Offline license

- `DeviceIdentityService` creates or loads a P-256 device key. On Android, `MainActivity` exposes a `MethodChannel` (`nfc_attendance/license_keystore`) backed by an Android Keystore key: the private key never leaves the keystore; the channel returns the public key, a fingerprint, and whether the key is hardware-backed, and signs messages for enrollment.
- **Enrollment:** the device signs a canonical enrollment request and shows an `NFCE1…` code.
- **License issuance:** in owner mode, the owner pastes the enrollment code, enters a customer name and optional duration, and the app signs an `NFCL1…` license with the owner private key supplied at owner unlock. Licenses are bound to the device public key, fingerprint, and installation id.
- **Activation:** the device verifies the owner signature with the embedded `LicenseConfig.ownerPublicKey`, checks the binding and validity window, stores the license code, and caches claims. Clock rollback is detected using a stored last-verified timestamp and a small tolerance (5 minutes). Expired, invalid, and not-activated states are separate. Enrollment codes older than 30 days (or dated in the future beyond the clock tolerance) are rejected when issuing a license.
- **Owner mode:** the owner pastes the private key on the owner unlock screen; it is verified against the embedded public key and stored in secure storage. The owner panel can generate licenses and exit owner mode. Only the public key is in the repository; the private key is never shipped.

### Backup and restore

- Backups are JSON files with an envelope (format version, schema version, export timestamp) and typed payloads generated with `json_serializable`.
- `BackupValidator` validates shape and invariants before any database change and accepts older backup versions (format 1 / schema 2) by mapping missing fields. License keys, device id, and expiry are excluded from backups; after restore the device keeps its own license values.
- Restore runs in a single Drift transaction: validate, delete current rows, insert payload, commit. A failure rolls back, so partial restores cannot corrupt data.
- `file_picker` selects a backup from Downloads/Drive; if Android does not expose a path, the file is copied to a private temporary location, restored, and removed afterwards.

## 8. Cross-cutting concerns

- **Errors:** features return `Result<T>` / throw typed `Failure`s (`DatabaseFailure`, `ExportFailure`, `LicenseFailure`, `BackupFailure`, …). `runGuarded` converts unknown exceptions into user-safe failures; `UserMessage` maps failures to short Persian text. Raw errors never surface in release builds.
- **Security boundaries:** release builds enable R8 minification with keep rules for NFC classes, the nfc_manager plugin, and secure storage; `allowBackup="false"`; only `android.permission.NFC` is requested. See [SECURITY_NOTES.md](SECURITY_NOTES.md).
- **Persian utilities:** `PersianFormat` converts digits and formats counts, percentages, and currency-free labels; `PersianCollation` normalizes Arabic `ي`/`ك`, removes ZWNJ for comparisons, and sorts by Persian alphabet order; `NationalCode` validates the Iranian check digit; `CardUid` normalizes hex UIDs.
- **Theme and accessibility:** white/emerald palette, text and status colors checked for ≥ 4.5:1 contrast against white, background, and soft surfaces in `test/core/app_colors_test.dart`; animations are finite so tests can settle; buttons meet 48 dp touch targets.

## 9. Design decisions and trade-offs

| Decision | Rationale | Trade-off |
|---|---|---|
| Pure `AttendanceRules` with injected `today` | Deterministic, 100% line-covered, one source of truth | Callers must pass the day boundary explicitly (`todayProvider` handles this) |
| Midnight settlement of today's taps | One shared denominator; no premature absences or >100% percentages | Today's head count is visible in the app before it appears in the report |
| Day overrides + manual presences instead of editing raw records | Auditable, reversible, keeps history explainable | More rows and an audit screen to maintain |
| Copy and patch a sanitized Excel template | Pixel-faithful layout, merges, widths, print setup without a spreadsheet library | Template changes require sanitizer and test updates; 25-session limit is structural |
| Database not encrypted at rest | Android app sandbox, PIN gate, `allowBackup=false`; key-store-bound encryption would break cross-device backup restore | Root access or a shared backup exposes data; documented in security notes |
| Device-bound licenses verified offline | Works with no internet; owner private key never ships | Moving to a new device requires issuing a new license; clock rollback checks are local |
| Bounded scan queue and serialized NFC lifecycle | Predictable memory and no silent drops; resilient to lifecycle races | Bursts above 100 events are refused with a visible message |
| Localized Android manifest entries with `material_ui` | `package:flutter/material.dart` is deprecated in Flutter 3.50; `material_ui` is the maintained successor | One extra direct dependency |
| UI strings hard-coded Persian | Small team, single locale; no ARB tooling overhead | Adding a language later requires extracting strings |
| Android-only release | NFC and keystore integration verified on Android only | iOS needs separate platform work |

## 10. Extending safely

- Add a rule change in `AttendanceRules` first, with tests for every branch, before touching the UI or the exporter.
- Keep `FormTemplateWriter` pure and deterministic; update `docs/EXCEL_TEMPLATE_MAP.md` and `excel_export_service_test.dart` when the template or cell contract changes.
- Run `dart run build_runner build --delete-conflicting-outputs` after changing Drift tables or `json_serializable` payloads, and commit the regenerated `.g.dart` files.
- Do not introduce a second way to compute sessions, absences, or percentages.
- Never commit real member data, client branding, keys, or keystores. See [CONTRIBUTING.md](../CONTRIBUTING.md) and [SECURITY.md](../SECURITY.md).
