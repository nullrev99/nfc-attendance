# Roadmap

NFC Attendance is an offline-first Android app for NFC check-in at clubs and organizations. This roadmap describes where the project is going and how contributors can help. It is a plan, not a promise; priorities may change based on real-world use and security review.

## Status

- **1.0.0** — source release: attendance rules, profiles, schedules, closures, corrections, Jalali reports, two Excel export modes, backups, PIN lock, offline licensing, tests, CI, and documentation.
- **Next** — signed release builds, broader real-device verification, and adoption by pilot clubs.

## Near term (1.1)

- Publish signed APK/AAB releases with checksums and installation notes.
- Complete the manual verification checklist on real NFC hardware, desktop Microsoft Excel, Google Sheets, and a physical printer.
- Add a short demo video/GIF and a public landing page.
- Improve accessibility: larger text layouts, screen-reader labels, and high-contrast checks beyond the current color tests.
- Add import/export helpers for migrating from spreadsheets without touching the attendance rules.
- Expand regression tests around Excel template changes and backup compatibility.
- Document a reproducible release process and a security review checklist.

## Later

- Evaluate an F-Droid build and reproducible-build requirements.
- Evaluate optional encrypted backups with a user-held key, without breaking restore-on-a-new-device.
- Research NFC cards with secure elements for stronger identity than UID-only tags.
- Evaluate an iOS build only if the NFC and secure-storage layers can be verified on real hardware.
- Consider a read-only desktop companion for reports, with explicit user consent and no hidden sync.

## Not planned

- Cloud accounts, telemetry, analytics, ads, or a mandatory network connection.
- Background NFC scanning.
- A second implementation of attendance rules outside `lib/features/attendance/domain/rules/`.
- Storing real member data, client branding, keys, or keystores in the repository.

## How to help

- Use the app in a real club and report concrete problems with synthetic examples.
- Add tests for rule, report, backup, and Excel changes.
- Improve Persian documentation and translate the English docs.
- Review the security notes and report vulnerabilities privately as described in [`SECURITY.md`](SECURITY.md).
- Open an issue before large changes so the approach can be agreed first.

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the development workflow.
