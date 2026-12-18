# Security Notes

This document records how NFC Attendance handles sensitive data, why the current design was chosen, and which residual risks remain. It describes the code in this repository; report new issues as described in [`SECURITY.md`](../SECURITY.md).

## 1. Data the app stores

| Data | Where | Sensitivity |
|---|---|---|
| Member names, age group, sport, size, birth year, entry year, selected flag | App-private SQLite database (`nfc_attendance.sqlite`) | Personal data |
| National code (کد ملی) | Same SQLite database, plain text; Excel exports (hidden column C); JSON backups | Sensitive personal data |
| NFC card UIDs | Same SQLite database | Identifiers; not secrets |
| Attendance records, schedule versions, overrides, audit log | Same SQLite database | Personal/operational data |
| PIN hash + salt, lockout state | `flutter_secure_storage` (Android Keystore-backed) | Secret material (hash only) |
| License code/claims, device key, owner key (owner mode only) | Secure storage / Android Keystore | Secrets/credentials |
| Excel exports, JSON backups | App documents directory; leave the device only via the system share sheet or a user-picked file | Contain personal data; backups also contain national codes |

The app has no network permission, no analytics, no crash reporter, and no remote accounts.

## 2. Database at rest

**Decision:** the SQLite database is not encrypted at the column or file level.

Rationale:

- The database lives in app-private storage; other apps cannot read it on a non-rooted device. The app is additionally protected by a 6-digit PIN and `android:allowBackup="false"`.
- Encrypting the database or columns with a key held in Android Keystore would bind backups to one device and break the "restore an old backup on a new phone" requirement. A key derived from the PIN would be lost when the PIN changes.
- Migration and performance risk was judged higher than the benefit given the existing sandbox and PIN gate.

**Residual risk:** someone with root access to an unlocked device, or anyone holding a shared backup file, can read the database contents. Treat backups and Excel exports as sensitive documents.

## 3. National code handling

The national code appears in the monthly form's hidden column C, and the app supports it as an optional member field.

- **Validation:** 10 digits, correct check digit (`NationalCode.isValid`); Persian and Arabic digits are normalized before validation.
- **Storage:** plain text in the app-private database, by the same reasoning as the database decision above.
- **Audit log:** never written. Audit snapshots record only `hasNationalCode: true/false`; this is covered by a test.
- **Logging and errors:** never logged and never included in error messages.
- **UI:** shown only on the member form/detail editing surface; elsewhere it is masked (`******5678` via `NationalCode.mask`).
- **Excel:** written only to column C, which is hidden in the template, and only when present.
- **Backups:** backups contain national codes. The backup screen warns in Persian before sharing a backup. A bad check digit already stored in the database never blocks a backup; the backup validator checks format only so data can always be saved.
- **Device locks:** changing the PIN requires the current PIN. Owner recovery can reset the PIN only after unlocking owner mode with the owner private key.

## 4. PIN and lockout

- **Derivation:** PBKDF2-HMAC-SHA256 with a random 16-byte salt (`Random.secure()`) and 60,000 iterations, computed off the UI thread; comparison is constant-time.
- **Storage:** hash and salt in `flutter_secure_storage`; plain PIN is never stored.
- **Lockout:** after five failed attempts, login is locked for an escalating period: 30 seconds, 1 minute, 5 minutes, 15 minutes, then 1 hour for further failures. Failed-attempt counters and lockout timestamps are kept in secure storage so they survive restarts.
- **Auto-lock:** `AutoLockWatcher` locks the session when the app has been in the background for at least 30 seconds.
- **PIN policy:** repeated digits and ascending/descending sequences are rejected during PIN setup.
- **Recovery:** a forgotten PIN is recovered by entering the owner private key on the owner recovery path and setting a new PIN; there is no universal bypass PIN in the code.

## 5. License system

- **Algorithms:** ECDSA on P-256 (`pointycastle`) with SHA-256; canonical JSON payloads; base64url codes with `NFCE1` (enrollment) and `NFCL1` (license) prefixes.
- **Device identity:** an Android Keystore P-256 key generated on the device. The private key is non-exportable; a `MethodChannel` returns the public key, a fingerprint, and whether the key is hardware-backed, and signs enrollment payloads. A software key store is used only where a platform keystore is unavailable (tests/desktop).
- **Device binding:** licenses embed and verify the device public key, fingerprint, and installation id. A license issued for one device does not activate on another.
- **Owner key:** the owner private key is entered only on the owner unlock screen, verified against the embedded public key, and stored in secure storage in owner mode. It can be removed by leaving owner mode. The owner panel signs licenses locally and shows them for copying/sharing.
- **Repository contents:** only the owner **public** key is committed (`lib/features/license/license_config.dart`). No private key, keystore, or password is in the repository or its history. `tool/generate_license_owner_key.dart` generates a new key pair for self-hosters and prints the public key; the private key is written only to the path the operator supplies.
- **Rollback/expiry:** the activation/repository checks enforce the license validity window and compare against a stored last-verified timestamp with a 5-minute tolerance to detect clock rollback. This is a local deterrent, not a tamper-proof DRM system.
- **Backups:** format-2 backups exclude `license_key`, `license_expiry_date`, and `device_id`. Restoring an older backup that still contains them keeps the current device's values.

## 6. Exports and backups leaving the device

- **Excel exports:** generated in the app documents directory and shared through the system share sheet. File names include the profile name and month; cell B2/D2 include profile header values. Files are plain `.xlsx` with no password, by design.
- **Backups:** JSON files under the app documents `backups/` directory; sharing sends the file through the share sheet. They contain all profiles, members, national codes, cards, attendance, schedules, overrides, and settings. They do **not** contain the PIN hash, license key, device id, or owner key.
- **Temporary files:** backup import copies content to a private temporary directory only when the file picker does not return a path, and cleans it up after restore. Excel writes go through a `.part` file and an atomic rename so a failed write cannot leave a truncated file under the final name.

## 7. Application hardening

- Release builds use R8 (`isMinifyEnabled = true`, `isShrinkResources = true`) with keep rules for NFC, the nfc_manager plugin, and secure storage.
- `AndroidManifest.xml`: `android:allowBackup="false"`, only `android.permission.NFC`, and `<uses-feature android:name="android.hardware.nfc" android:required="false" />`.
- Error handling: in release builds, Flutter errors are suppressed from console output, uncaught async errors are contained, and broken widgets show a short Persian fallback. Raw exception text (which may contain names, card IDs, or paths) is never displayed; `Failure` objects map to Persian user messages.
- Debug/profile manifests contain Flutter's default `INTERNET` permission for development tooling; release does not.
- CI and release signing: the repository contains no keystore. Local release builds without `android/key.properties` fall back to the debug signing key and **must not be distributed**. The GitHub release workflow requires all signing secrets and fails if any is missing.

## 8. Known limitations and residual risks

- **UID-only identification:** an NFC UID proves which tag serial was presented, not who presented it. UIDs can be cloned with writable tags. Higher assurance requires cards with secure elements and challenge-response, which is out of scope for this release.
- **Rooted or compromised device:** the app sandbox, secure storage, and Keystore protections assume a non-rooted, uncompromised Android device.
- **Device clock is trusted:** day keys use the local clock. Rollback detection exists only for license verification and uses a small tolerance.
- **Plain exports and backups:** anyone who obtains a shared file can read it.
- **No database encryption at rest** (see section 2).
- **Foreground-only NFC:** taps while the app is in the background are ignored by design.
- **Local license verification:** a determined attacker with a modified build can bypass client-side license checks; the license system protects honest distribution, not a modified APK.

## 9. Reporting a vulnerability

Please follow [`SECURITY.md`](../SECURITY.md). Do not include real member data, national codes, card UIDs, backups, or keys in a report; use synthetic examples.
