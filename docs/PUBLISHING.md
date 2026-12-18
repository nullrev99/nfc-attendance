# Publishing and Launching NFC Attendance

This is the end-to-end checklist for taking the local repository from commit `7a773b7` to a public, well-presented GitHub project — and then giving it the best honest chance in OpenAI's **Codex for Open Source** program.

The repository is already prepared: tests pass, analysis is clean, the license and community files exist, the Excel template is sanitized, and no keys or personal data are committed. What remains is creating the GitHub repository, configuring it properly, publishing a signed release, getting real users, and applying only if you are eligible.

> **Honesty rule:** never inflate stars, downloads, users, or maintainer claims. The program terms allow OpenAI to verify ownership, affiliation, and maintainer role, and to revoke benefits for false or misleading information.

## 0. Pre-flight check (already done)

Run these once more in the repository root before pushing:

```bash
git status                      # expected: clean, on main
flutter analyze --no-pub        # expected: No issues found
flutter test --no-pub --reporter compact --timeout 180s
git ls-files | grep -E '(local\.properties|key\.properties|\.jks$|\.keystore$|GeneratedPluginRegistrant|gradlew)' || echo "no secrets or generated files tracked"
```

Expected: **237 tests passing**, no analyzer issues, and no ignored files tracked. If you edit code after this, repeat the checks and see [`CONTRIBUTING.md`](../CONTRIBUTING.md).

## 1. Prepare your GitHub identity

1. Create a GitHub account at <https://github.com/signup> if you do not have one.
2. Verify your email address.
3. Open **Settings → Public profile** and make your profile public:
   - use your real name or a consistent maintainer name;
   - add a short bio that mentions the project;
   - add a profile photo and, if you have one, a website;
   - keep the profile public — the program form requires it.
4. Enable two-factor authentication (**Settings → Password and authentication**).
5. Add an SSH key or a personal access token for pushing.

Recommended profile bio:

```text
Flutter/Dart developer · maintainer of NFC Attendance (offline NFC attendance for clubs)
```

## 2. Create the repository and push

Pick a clear name. **`nfc-attendance`** is preferable to underscores for search and URLs.

### Option A — GitHub CLI (recommended)

```bash
# Windows: winget install --id GitHub.cli
# macOS:   brew install gh
gh auth login
gh repo create nfc-attendance \
  --public \
  --description "Offline, privacy-first NFC attendance for clubs — Persian RTL Flutter app with Jalali reports and Excel export." \
  --source=. \
  --remote=origin \
  --push
```

### Option B — Website + plain git

1. Open <https://github.com/new>.
2. Repository name: `nfc-attendance`.
3. Visibility: **Public**.
4. Do **not** initialize with a README, `.gitignore`, or license — this repository already has them.
5. Create the repository, then:

```bash
git remote add origin https://github.com/<you>/nfc-attendance.git
# or: git remote add origin git@github.com:<you>/nfc-attendance.git
git push -u origin main
```

Replace `<you>` with your GitHub username. If the default branch is not `main`, fix it in **Settings → Branches**.

### Verify

- The repository page shows the English README, four screenshots, license badge, and file tree.
- `git remote -v` points to your repository.
- `git status` shows `main` tracking `origin/main` and a clean tree.

## 3. Configure repository settings

Open **Settings** and the repository home page.

### About section (top right of the repository page)

Description:

```text
Offline, privacy-first NFC attendance for clubs — Persian RTL Flutter app with Jalali reports, SQLite storage, and a print-ready Excel export.
```

Website: leave empty unless you publish a landing page.

Topics (type one at a time):

```text
flutter, dart, nfc, attendance, offline-first, privacy, persian, jalali, android, sqlite, drift, riverpod, excel, club-management, material-3
```

### Social preview

Upload `docs/social_preview.png` under **Settings → General → Social preview**. It is 1280×640 and shows the real screens. The image contains a placeholder URL (`github.com/<you>/nfc-attendance`); if you want a polished preview, edit the image text to your real URL before uploading.

### Features

- Enable **Discussions** (community questions and ideas; keep issues for bugs and tasks).
- Disable **Wiki** unless you plan to maintain it.
- Enable **Sponsorships** only if you have a funding setup and want it shown.
- Enable **Preserve this repository** if you want an archival copy outside GitHub; optional.
- Keep **Issues** and **Pull requests** enabled.

### Security

In **Settings → Security** (names may vary slightly by GitHub plan/UI):

- Enable **Private vulnerability reporting**.
- Enable **Dependabot alerts** and **Dependabot security updates**.
- Enable **Secret scanning** and **Push protection** (available on public repositories).
- Enable **CodeQL** only if your repository shows Dart/Flutter support; otherwise skip it rather than leaving a failing workflow.

The repository already contains [`SECURITY.md`](../SECURITY.md), [`CODE_OF_CONDUCT.md`](../CODE_OF_CONDUCT.md), issue templates, and a PR template.

### Actions

- Allow GitHub Actions for this repository.
- Set default workflow permissions to **Read repository contents** (the release workflow explicitly asks for `contents: write`).
- Do not add signing secrets until you reach section 5.

### Branch protection (optional, recommended)

Create a ruleset or branch protection rule for `main`:

- require status checks: **Analyze and test** (from the CI workflow);
- require branches to be up to date; block force pushes;
- require linear history (optional);
- allow the repository admin to merge so you are not locked out as a solo maintainer.

### Labels and projects (5 minutes that make the repo look cared for)

Create or verify these labels (default labels are a good start):

`good first issue`, `help wanted`, `documentation`, `testing`, `accessibility`, `security`, `bug`, `enhancement`, `question`.

Create one GitHub Project board named **Maintenance** with columns `Triage`, `Planned`, `In progress`, `Review`, `Done`, and link it in the README after it exists.

## 4. Verify CI and add live badges

1. Open **Actions → CI** and confirm the first run is green on `main`.
2. Once the workflow has run, replace the static badges in `README.md` and `README.fa.md` with live ones (keep the license and Flutter badges):

```markdown
[![CI](https://github.com/<you>/nfc-attendance/actions/workflows/ci.yml/badge.svg)](https://github.com/<you>/nfc-attendance/actions/workflows/ci.yml)
[![License: AGPL-3.0-or-later](https://img.shields.io/badge/license-AGPL--3.0--or--later-2563eb.svg)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/<you>/nfc-attendance?display_name=tag)](https://github.com/<you>/nfc-attendance/releases)
[![Last commit](https://img.shields.io/github/last-commit/<you>/nfc-attendance)](https://github.com/<you>/nfc-attendance/commits/main)
[![Code size](https://img.shields.io/github/languages/code-size/<you>/nfc-attendance)](https://github.com/<you>/nfc-attendance)
```

Add a **Community Standards** check: **Insights → Community Standards** should be green for README, license, contributing, code of conduct, security policy, issue templates, and pull request template. GitHub also shows a **Security** tab with private reporting and Dependabot alerts.

## 5. Build and publish a signed Android release

The repository contains no keystore or secrets. Never commit them.

### 5.1 Create a keystore once

```bash
keytool -genkey -v -keystore upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Store the keystore and passwords offline in at least two safe places. Losing them means you cannot publish updates under the same app identity.

### 5.2 Add repository secrets

Open **Settings → Secrets and variables → Actions → New repository secret** and add all four:

| Secret | Value |
|---|---|
| `KEYSTORE_BASE64` | Base64 of `upload-keystore.jks` |
| `KEYSTORE_PASSWORD` | Keystore password |
| `KEY_ALIAS` | `upload` (or your alias) |
| `KEY_PASSWORD` | Key password |

PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks")) | Set-Clipboard
```

Linux/macOS:

```bash
base64 -w0 upload-keystore.jks    # macOS: base64 -i upload-keystore.jks
```

### 5.3 Test the workflow before tagging

1. Open **Actions → Android release → Run workflow** on `main`.
2. Wait for the run to finish.
3. Download the `nfc-attendance-release` artifact and verify it contains:
   - `app-arm64-v8a-release.apk`;
   - `app-armeabi-v7a-release.apk`;
   - `app-release.aab`;
   - `SHA256SUMS.txt`.
4. Install the arm64 APK on a real NFC phone and complete the manual checklist in [`TEST_REPORT_FA.md`](TEST_REPORT_FA.md).

Until signed builds are verified on a device, do not attach them to a public release as "tested".

### 5.4 Tag version 1.0.0

Create the tag only after the manual run is green:

```bash
git tag -a v1.0.0 -m "NFC Attendance 1.0.0"
git push origin v1.0.0
```

The release workflow runs analysis and tests, builds the signed APK/AAB, writes `SHA256SUMS.txt`, uploads artifacts, and creates a **draft GitHub release** with auto-generated notes.

### 5.5 Review and publish the release

Edit the draft release:

- Title: `NFC Attendance 1.0.0`
- Attach or keep the three binaries and `SHA256SUMS.txt`.
- Add clear release notes using the template in section 10.
- Mark it as the latest release and publish.

Include this installation note in the release body:

```text
Install the arm64 APK on most modern Android phones (Android 7.0+ with NFC).
For older 32-bit devices use the armeabi-v7a APK.
Verify SHA-256 checksums from SHA256SUMS.txt before installing.
The AAB is for Google Play; most users do not need it.
```

## 6. Verify the public repository like a visitor

Open the repository in a private/incognito window and check:

- [ ] README renders with screenshots, badges, and no broken relative links.
- [ ] `LICENSE` is detected as **AGPL-3.0** in the sidebar.
- [ ] The Releases page lists `v1.0.0` with APK, AAB, checksums, and notes.
- [ ] CI is green and the badge is live.
- [ ] Security tab shows the policy and private reporting; Dependabot is active.
- [ ] Issues show bug/feature templates; Discussions are enabled.
- [ ] `docs/social_preview.png` appears when sharing the link.
- [ ] Topics appear in search and the Mobile/Flutter topic pages.
- [ ] Every link in the docs works (the local link checker reports 0 broken links).

## 7. Launch and adoption plan (the part that actually raises acceptance odds)

A new repository with no users is not a "widely used project". Adoption is earned through real usefulness, not promotion tricks. Treat the following as a 30/60/90-day plan.

### Week 1 — make it demonstrable

- Record a 45–90 second screen recording on a real phone: open app, scan two cards, show today's count, open the reports screen, export an Excel file, open it in Excel. Post it as a YouTube/Aparat link and/or convert to GIF; add it to the README demo section.
- Add a short "Who is it for" section or link to the README if feedback shows confusion.
- Ask 3–5 club administrators you know to try the signed APK with synthetic or their own data on their own device. Get permission before naming them.
- Create 5–8 small, well-scoped issues labelled `good first issue` or `help wanted`, for example:
  - add a screenshot of the reports screen to the docs;
  - improve Persian README wording;
  - add a test for a specific backup validation branch;
  - add an accessibility label to one scanner widget;
  - document how to restore a backup from Google Drive;
  - translate `docs/ARCHITECTURE.md` sections to Persian.

Do not create issues you do not intend to review and respond to.

### Weeks 2–4 — distribution (no spam)

Share in places where an offline NFC/Persian club attendance app is genuinely relevant, following each community's self-promotion rules:

- Flutter/Dart communities: Reddit `r/FlutterDev`, relevant Discord/Slack channels, Dev.to post "Building an offline NFC attendance app with Flutter, Drift, and a sanitized Excel template".
- Persian developer communities and sports-club management groups; write a short Persian post with screenshots and the APK link.
- Open-source directories: `awesome-flutter` lists (via a normal pull request if it fits their scope), F-Droid submission once reproducible-build requirements are handled, AlternativeTo, Product Hunt (only with a real demo video).
- Show HN: post the technical angle, not marketing copy, e.g. "Show HN: Offline NFC attendance in Flutter with a template-patched Excel export".
- Local sports clubs, schools, and coaches: direct outreach with a one-page PDF or a demo video and a clear privacy story.

Track honestly: stars, forks, watchers, release download counts, unique clubs giving feedback, issues opened and response time, and contributors. Put a short "Adoption" section in the README only with verifiable numbers or named users with permission.

### Months 2–3 — become an active maintained project

- Ship at least one patch release (`1.0.1`) that fixes a real bug or improves docs, with tests.
- Respond to every issue within 48 hours, even if only to triage.
- Review and merge at least one external contribution if one arrives.
- Keep Dependabot pull requests moving: run CI, merge safe updates weekly.
- Write one maintainer blog post or issue about how the attendance rules or Excel template work; link it from Discussions.
- Add a real `CHANGELOG` entry for every release and keep the roadmap current.

## 8. OpenAI Codex for Open Source program

Source checked 2026-12-18: <https://developers.openai.com/codex/codex-for-oss>, application form <https://openai.com/form/codex-for-oss/>, terms <https://developers.openai.com/codex/codex-for-oss-terms>.

### What the program offers

- Six months of ChatGPT Pro with Codex.
- Conditional access to Codex Security.
- API credits through the Codex Open Source Fund ($1 million fund) for maintainer workflows, review automation, release workflows, and core OSS work.

Applications are reviewed on a rolling basis; selected applicants are notified by email. There is no guarantee of acceptance.

### Eligibility factors OpenAI lists

The terms say OpenAI may consider:

- repository usage;
- ecosystem importance;
- evidence of active maintenance;
- the applicant's role or permissions in the repository;
- program capacity;
- accurate and complete information;
- a valid ChatGPT account and public GitHub profile/repository.

The program is **void where prohibited or restricted by law**. OpenAI services are not available in some countries, including Iran. Do not use a VPN, another person's identity, or false country/affiliation information — the terms allow rejection or revocation for misleading information, and OpenAI may verify identity and repository control. If you are not in an eligible jurisdiction, you cannot honestly qualify; focus on the project or apply only after you have a genuine eligible account and location.

### When to apply

| Situation | Advice |
|---|---|
| Fresh repository, no users, no release | Wait. Build a release and 2–4 weeks of real activity first. |
| Working signed release, small real user base, active commits | Apply if you are eligible. Explain the niche and why it matters. |
| Widely used project with contributors and issues | Apply now; that is the intended profile. |

The program is aimed at widely used or important open-source projects, so a brand-new single-maintainer niche app has a lower baseline chance. The honest ways to improve it are: real clubs using the app, a signed release, a clear demo, active maintenance over weeks, responsive issue handling, and an application that demonstrates why offline/privacy-first attendance for Persian-speaking clubs is valuable infrastructure.

### Application form fields

- **First name / Last name:** your real name as on your ChatGPT account.
- **Email:** the email associated with your ChatGPT account.
- **GitHub username:** make sure your profile is public.
- **GitHub repository URL:** the public URL, e.g. `https://github.com/<you>/nfc-attendance`. The form asks for one URL; use the main project.
- **Describe your role:** choose **Primary maintainer** only if you are the primary maintainer of this repository; choose **Core maintainer** if you have write access to a larger project.

### Application narrative template

Write in English, 150–250 words, and replace bracketed values with real numbers you can verify:

```text
I am the primary maintainer of NFC Attendance (https://github.com/<you>/nfc-attendance), an offline-first Flutter/Android app that records club attendance with NFC cards and produces Jalali monthly reports and a print-ready Excel form in Persian.

Why it matters: clubs and youth programs in Persian-speaking communities still track attendance on paper or fragile spreadsheets. Existing tools assume internet access, cloud accounts, and Latin calendars. NFC Attendance works with no network permission and no telemetry, keeps data on the device, follows club rules for closures, extra sessions, mid-month joiners, and leavers, and exports the same monthly form the clubs already use. [N] clubs with [M] members currently use the signed release [only if true; otherwise describe pilots/trials accurately].

The project has [X] GitHub stars, [Y] forks, [Z] release downloads, [C] contributors, and a 237-test suite covering rules, migrations, Excel output, backup/restore, security, performance, and stress cases. CI runs on every push. I maintain the roadmap, review issues, cut releases, and keep security notes current.

I would use Codex to triage Persian-language bug reports, generate regression tests for rule and Excel-template changes, review dependency and backup migrations, assist with accessibility and localization work, and prepare release checks. Codex Security would help review the offline license and backup paths. The project is AGPL-3.0-or-later and all community files, security policy, and documentation are public.
```

If the project is not yet widely used, do not invent adoption. Instead be specific about the gap it fills and the concrete maintenance work you will do.

### After applying

- Keep shipping and responding to issues while you wait; reviewers may check recent activity.
- Do not submit duplicate applications or multiple accounts.
- If selected, redeem benefits within the period stated in the email; benefits are personal and non-transferable.
- If declined or no response, keep improving adoption and re-apply only if the program allows it after meaningful new activity.

## 9. Maintenance cadence

- **Every push:** CI must be green; never merge with failing checks.
- **Every bug fix:** add a regression test first.
- **Every release:** add a `CHANGELOG.md` entry, tag `vX.Y.Z`, publish notes, verify artifacts and checksums, update the roadmap.
- **Weekly:** triage issues, review Dependabot PRs, look at Discussions.
- **Monthly:** check security notes and dependencies; refresh screenshots/samples if UI/Excel changes.
- **Never:** commit `android/key.properties`, `*.jks`, `android/local.properties`, real member data, backups, or keys.

## 10. Copy-paste kit

### Repository description

```text
Offline, privacy-first NFC attendance for clubs — Persian RTL Flutter app with Jalali reports, SQLite storage, and a print-ready Excel export.
```

### Release notes for 1.0.0

```markdown
# NFC Attendance 1.0.0

First public source release.

## Highlights

- Offline NFC check-in with a serialized scanner lifecycle, bounded scan queue, duplicate suppression, and clear Persian feedback.
- Independent profiles, versioned class schedules, closures, extra sessions, manual attendance, and an audit log.
- Pure attendance rules engine with 100% line coverage in the domain layer.
- Jalali monthly reports with warnings when schedule and expected sessions disagree.
- Two Excel export modes (filled report and blank form) from a sanitized, unbranded template with live COUNTIF/percentage formulas and print-ready layout.
- PIN lock, secure storage, offline ECDSA P-256 device-bound licensing, and versioned JSON backup/restore.
- 237 passing tests, static analysis clean, CI on Linux, and synthetic sample workbooks.

## Install

- Download `app-arm64-v8a-release.apk` for most modern Android phones (Android 7.0+ with NFC).
- Download `app-armeabi-v7a-release.apk` for 32-bit devices.
- Verify files against `SHA256SUMS.txt`.
- `app-release.aab` is for Google Play distribution.

## Known limitations

- Android only; iOS is not supported in this release.
- Foreground scanning only; NFC UID-only identification.
- Device clock is trusted for day keys.
- Maximum 25 session columns per monthly export.
- Database is not encrypted at rest; see docs/SECURITY_NOTES.md.

## License

AGPL-3.0-or-later. Third-party notices are in NOTICE.
```

## 11. Troubleshooting

| Problem | Fix |
|---|---|
| `remote origin already exists` | `git remote set-url origin https://github.com/<you>/nfc-attendance.git` |
| GitHub shows "default branch" wrong | **Settings → Branches → Default branch** and change to `main`. |
| CI fails on `libsqlite3-dev` | Both workflows install it on Ubuntu; keep those steps. |
| Release workflow fails on missing secret | Add all four secrets; the workflow intentionally refuses to fall back to debug signing. |
| Tag exists, but no release created | Open the workflow run; check the tag starts with `v`; edit/publish the draft release under **Releases**. |
| `dart format` check fails | `dart format lib test tool`, run tests, commit. |
| Large file rejected by GitHub | The repo is ~1.6 MiB; do not commit `build/`, keystores, videos, or backups. Use Reels/YouTube for demo videos. |
| README image broken | Keep screenshot paths relative (`docs/screens/...`) and names exact. |
| Social preview looks wrong | Upload the 1280×640 `docs/social_preview.png` in repository settings. |

## 12. Final go-live checklist

- [ ] Public GitHub repository created, default branch `main`.
- [ ] CI green on `main`; live badges added.
- [ ] About description, topics, website, and social preview configured.
- [ ] Discussions, private vulnerability reporting, Dependabot, secret scanning enabled.
- [ ] Community Standards check green.
- [ ] Four signing secrets added; signed build verified on a real NFC device.
- [ ] `v1.0.0` tag pushed; draft release reviewed, checksums attached, published.
- [ ] 30/60/90-day launch plan started; real pilot users giving feedback.
- [ ] Application submitted only if you are genuinely eligible, with accurate metrics.
