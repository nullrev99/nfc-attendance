# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| 1.0.x | Yes |
| Older | No |

## Reporting a vulnerability

Please **do not open a public issue** for security vulnerabilities or for anything that exposes personal data.

1. **Preferred once the repository is on GitHub:** use GitHub private vulnerability reporting — open the repository's **Security** tab and choose **Report a vulnerability**. This keeps the details private and visible only to the maintainer.
2. **Alternative:** contact the maintainer privately via Eitaa at [@SnakeOfPython](https://eitaa.com/SnakeOfPython) and ask for a secure channel to share details.

Please include:

- affected version and commit hash (if known);
- a short description of the issue and its impact;
- steps to reproduce, ideally with **synthetic** data only;
- any suggested mitigation.

**Do not include** real member names, national codes, phone numbers, addresses, card UIDs, backups, license codes, keystores, or private keys. Use made-up values.

## What to expect

- Acknowledgement within 7 days.
- An initial assessment and severity estimate, then updates as the investigation proceeds.
- Coordinated disclosure: we aim to release a fix and publish an advisory (or credit in `CHANGELOG.md`) before or alongside public discussion, typically within 90 days of the report unless otherwise agreed. Credit is given unless you prefer otherwise.

## In scope

- Application code in `lib/` (attendance rules, authentication, licensing, backup/restore, Excel export, database handling).
- Android configuration in `android/` (permissions, exported components, manifest settings, release build rules).
- The bundled Excel template, `tool/sanitize_template.py`, and documented guarantees about them.
- CI workflows and repository configuration that could leak secrets or publish unintended artifacts.

## Out of scope

- Attacks that require a rooted or otherwise compromised device, or physical access to an unlocked device.
- Cloning or copying NFC cards (UID-only identification is a documented limitation: an NFC UID proves which tag was presented, not who presented it).
- Server-side or network vulnerabilities — the app is offline and has no network permission.
- Social engineering and denial-of-service against an attacker's own device.
- Missing features already documented under "Known limitations" in `README.md` (for example, iOS support, background NFC scanning, database encryption at rest).
- License checks bypassed in a modified build (client-side licensing is a distribution mechanism, not tamper-proof DRM); reports about the canonical repository's behavior are still welcome.

## Safe harbor

We consider security research conducted in good faith and limited to your own devices and data to be authorized under this policy. Do not access other people's data, degrade the app for others, or publicly disclose the issue before coordinated disclosure. We will not pursue legal action for research that follows these guidelines.

## Related documents

- [`docs/SECURITY_NOTES.md`](docs/SECURITY_NOTES.md) — threat model, sensitive data handling, and residual risks.
- [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) — community standards.
