# Privacy Policy

**NFC Attendance** is an offline Android application for recording attendance with NFC cards. This policy explains what the app does with data. It applies to the source code in this repository and to builds made from it.

**Last updated:** 2026-12-18

## Summary

- The app does **not** collect, transmit, sell, or share personal data with the developer or any third party.
- The app has **no internet permission** in release builds, no analytics, no advertising, and no crash reporting.
- All data stays in the app's private storage on the device unless you explicitly export or share a file.
- The only Android permission requested by the release build is **NFC**.

## Data stored on the device

The app stores the following in an app-private SQLite database:

- member names, age group, sport, size, birth year, entry year, and a "selected" flag;
- optional national code (کد ملی), validated with its check digit;
- NFC card UIDs assigned to members;
- attendance records, schedules, closures, extra sessions, membership periods, and an audit log;
- app settings such as the organization name and the active profile.

The database is protected by the Android app sandbox and the app's 6-digit PIN. It is **not** encrypted at rest; this trade-off is documented in [`docs/SECURITY_NOTES.md`](docs/SECURITY_NOTES.md). Android cloud backup is disabled (`android:allowBackup="false"`).

## Data that leaves the device

Data leaves the device only when you choose to:

- **Export an Excel report** and send it through the system share sheet or save it to a location you pick.
- **Create a JSON backup** and share or store it yourself.
- **Copy a license or enrollment code** for offline license activation.

These files can contain personal data. Treat them as sensitive documents. The app does not upload them anywhere.

## Permissions

| Permission | Why |
|---|---|
| `android.permission.NFC` | Read NFC tags for check-in. |

Release builds do not request internet, location, contacts, camera, microphone, or storage permissions. Debug/profile builds may include Flutter's development-only internet permission for tooling; that permission is not in the release manifest.

## National code and other sensitive fields

The national code is optional, validated, masked in the UI, excluded from the audit log, and written only to the hidden national-code column of the Excel form. It is included in JSON backups, and the backup screen warns before sharing. See [`docs/SECURITY_NOTES.md`](docs/SECURITY_NOTES.md) for details.

## Licensing

License verification is local. A device shows an enrollment code; the owner signs a device-bound license offline. The app contains only the owner **public** key. No license check sends data to a server.

## Children

The app may be used by organizations that manage youth programs. The organization operating the app is responsible for obtaining any consent required by applicable law and for controlling access to exported files and backups.

## Retention and deletion

Data remains on the device until you delete it. You can remove individual records through the app, restore a backup, or uninstall the app to remove its private database. Exported files and backups remain wherever you saved or shared them; delete them separately.

## Changes

Material changes to this policy will be recorded in [`CHANGELOG.md`](CHANGELOG.md) and in this file. Because the app is offline, a new build is required for code changes.

## Contact

For privacy questions, open an issue **without personal data**, or contact the maintainer privately as described in [`SECURITY.md`](SECURITY.md). Do not send real member data, national codes, card UIDs, backups, or keys.
