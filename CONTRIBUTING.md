# Contributing to NFC Attendance

Thank you for considering a contribution. This project is an offline, Persian-first Android app for club attendance; correctness of attendance rules, data safety, and privacy matter more than feature count. Please read this guide and the [Code of Conduct](CODE_OF_CONDUCT.md) before opening an issue or a pull request.

## Before you start

- Check existing issues and pull requests to avoid duplicate work.
- For security problems, **do not open a public issue** — follow [SECURITY.md](SECURITY.md).
- For larger changes (new features, schema changes, Excel layout changes), open an issue first to agree on the approach.
- Never post real member data, national codes, phone numbers, card UIDs, backups, or keys in issues, pull requests, tests, fixtures, or screenshots. Use synthetic examples. The maintainer may edit or remove content that exposes personal data.

## Development setup

Requirements: Flutter 3.50.1 stable (Dart 3.14), JDK 17, Android SDK for device builds. On Linux you also need `libsqlite3-dev` for the database tests.

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub --reporter compact --timeout 180s
```

Both analysis and the full test suite must pass before a pull request is ready. The suite takes a couple of minutes because it includes stress and performance tests.

Useful commands:

```bash
# Format changed Dart files (the repository is dart-format clean)
dart format lib test tool

# Regenerate Drift / json_serializable code after changing tables or payloads
dart run build_runner build --delete-conflicting-outputs   # commit the .g.dart files

# Regenerate synthetic Excel samples (PowerShell; use export VAR=... on Unix shells)
$env:NFC_SAMPLES_DIR = "$env:TEMP\excel_samples"
flutter test --no-pub test/features/reports/excel_export_service_test.dart

# Regenerate screenshots
flutter test tool/screenshots/screens_test.dart --update-goldens
```

## Project conventions

- **One source of truth for rules.** Sessions, absences, percentages, and marks are computed only by `AttendanceRules` in `lib/features/attendance/domain/rules/`. Do not duplicate that logic in widgets, repositories, or the Excel writer.
- **Pure domain.** `domain/` code must not import Flutter, Drift, or file I/O. Pass time explicitly (`today`, `now`) instead of reading the clock inside domain logic.
- **Layered features.** `presentation/` uses Riverpod providers; `data/` implements interfaces declared in `domain/`. Keep platform calls behind interfaces so tests can use fakes.
- **Persian, RTL, and accessible.** User-facing strings are Persian; digits in the UI are Persian; layouts must work right-to-left at 360 dp width and 1.3× text scale. Run `no_english_leak_test.dart` and add new screens where appropriate. Maintain at least 4.5:1 contrast for text/status colors (see `test/core/app_colors_test.dart`).
- **Errors are user-safe.** Convert unexpected exceptions to typed `Failure`s with short Persian messages. Never display or log raw exceptions, card IDs, names, or national codes in release paths.
- **Typed, linted Dart.** The analyzer runs with strict casts, inference, and raw types plus the lints in `analysis_options.yaml`. Avoid `print`; use the existing patterns.
- **Dependencies:** prefer the packages already in `pubspec.yaml`. Adding a dependency requires a clear justification in the pull request (maintenance status, license compatibility, offline behavior). Dev-only packages are preferred for test tooling.
- **Generated files** (`*.g.dart`, `pubspec.lock`) are committed; regenerate them with the commands above rather than editing by hand.

## Data and privacy rules

- All fixtures, screenshots, and sample workbooks must use synthetic names and data. The sample fixtures use made-up members and a sample month.
- Do not add real Excel forms, logos, organization names, or client-branded material. The bundled template must stay generic and unbranded.
- Do not commit `android/key.properties`, `*.jks`, `*.keystore`, `android/local.properties`, `.env*`, private keys, backups, or build outputs. They are covered by `.gitignore`; if you spot a leak in history, report it privately.
- If you change the Excel template, update it with `tool/sanitize_template.py` (or keep the same guarantees by hand), and update `test/features/reports/excel_export_service_test.dart` and `docs/EXCEL_TEMPLATE_MAP.md`. The bundled template must never contain macros, images, drawings, VML, external links, shared strings, or personal data.
- Keep the owner public key the only license-related key in the repository. Never add an owner private key or test key that could be mistaken for production credentials.

## Tests

- Add or update tests for every behavior change. Bug fixes should come with a test that fails without the fix.
- Rule changes need branch-level tests in `test/features/attendance/rules/attendance_rules_test.dart`.
- Report and Excel changes belong in `test/features/reports/`; export output is deterministic, so assert exact bytes or structure where practical.
- Migration changes need a fixture-based upgrade test.
- Performance tests assert generous regression guards (CI-safe); report the printed `PERF …` numbers in the pull request if you touch those paths.
- Do not weaken or skip tests to make a change pass; fix the behavior or explain in the pull request why a test is wrong.

## Documentation and translations

- `README.md` is the primary README in English; `README.fa.md` is its Persian counterpart. Update both when features, commands, or requirements change.
- English technical docs live in `docs/ARCHITECTURE.md`, `docs/TESTING.md`, `docs/ATTENDANCE_RULES.md`, `docs/EXCEL_TEMPLATE_MAP.md`, and `docs/SECURITY_NOTES.md`.
- Persian user and release docs live in `docs/USER_GUIDE_FA.md`, `docs/RELEASE_BUILD_FA.md`, and `docs/TEST_REPORT_FA.md`. Keep user-facing terminology consistent with the app's strings.
- Add notable changes to `CHANGELOG.md` under the unreleased section.

## Pull requests

- Keep changes focused; separate refactors from behavior changes when possible.
- Write commit messages in the imperative mood with a short summary, e.g. `Fix closure handling for extra sessions` or `Add monthly summary tests`.
- Fill in the pull request template and confirm:
  - [ ] `flutter analyze --no-pub` passes
  - [ ] `flutter test --no-pub` passes
  - [ ] New behavior has tests
  - [ ] No real personal data, client branding, keys, keystores, or secrets are included
  - [ ] User-facing strings and layouts are Persian and RTL-friendly
  - [ ] Docs are updated when behavior changes
- The CI workflow must be green before merge. A maintainer may request changes for scope, privacy, or correctness.

## License of contributions

By contributing, you agree that your contributions are licensed under the **GNU Affero General Public License v3.0 or later** (`AGPL-3.0-or-later`), the same license as this project. Do not submit code you cannot license this way. If you include third-party code or assets, state their source and license and add them to `NOTICE` and, for fonts/assets, include the license text.

## Questions

For general questions, open an issue with the `question` label or contact the maintainer via Eitaa ([@SnakeOfPython](https://eitaa.com/SnakeOfPython)). Never include personal data in messages or attachments.
