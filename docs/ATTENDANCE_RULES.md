# Attendance Rules

All of these rules are implemented in one pure service: `lib/features/attendance/domain/rules/` (`AttendanceRules`, `DayKey`, `PersianWeekday`). The dashboard, history, reports, statistics, and the Excel export must call it. No other code may compute sessions, absences, or percentages.

## 1. Time and calendar
- A **day** is the local calendar day of the tap, stored as Gregorian `YYYY-MM-DD` (`attendance_records.date_only`, `DayKey`). Jalali conversion happens only for display and reports.
- Day arithmetic uses a UTC midnight internally, so daylight-saving changes can never shift a day.
- Week order is Saturday to Friday. `PersianWeekday.fromDartWeekday` is the only conversion from Dart's `weekday` (Mon=1…Sun=7). It is tested against `shamsi_date` for 800 consecutive days.
- Class weekdays are stored as a 7-bit mask (Saturday = bit 0 … Friday = bit 6), so they never depend on locale.

## 2. Day classification (exactly one per day per profile)

| Override | Schedule says class day | Schedule says not class day | No schedule |
|----------|-------------------------|-----------------------------|-------------|
| none | **classDayHeld** | notClassDay | noSchedule |
| closed | closed | closed | closed |
| extraSession / held | classDayHeld | **extraSession** | extraSession |

- The schedule in force on a day is the latest version with `effectiveFrom ≤ day`. When two versions share a date, the later one wins. Changing the schedule never changes days before its effective date.
- **Sessions** are `classDayHeld` and `extraSession` days.

## 3. Today rule
- Only **days that have ended** are official sessions.
- Today and future session days count as *planned* (`remainingPlannedSessions`).
- Today's taps are saved at once and shown in the app, but they enter the official report and the Excel file **from tomorrow**.
- Why: the template computes `درصد حضور = مجموع حضور ÷ AG1` with one shared denominator. Counting today for some people and not others would either push percentages over 100% or turn "hasn't tapped yet" into an absence. The export sheet shows this in Persian: «جلسه امروز از فردا در گزارش و خروجی اکسل می‌آید».
- The export sheet states this in Persian: «جلسه امروز از فردا در گزارش و خروجی اکسل می‌آید».
- This rule keeps one shared denominator for the whole month: percentages can never exceed 100%, and a day that is still in progress never produces absences.

## 4. Who is expected
- A member is expected on a session day if one of their membership periods covers it (inclusive start and end; an open end means still a member).
- A presence on a session day always counts as present, even outside a membership period, because the person was physically there.

## 5. Marks (template conventions)
| Situation on an official session | Mark |
|---|---|
| present | `ح` |
| expected and not present | `غ` |
| not a member that day | empty |

Closed, non-class, and no-schedule days are **not sessions**. They get no column in the export and produce no absences. Taps on those days are kept in history (`presencesOutsideSessions`) and never count toward any total.

## 6. Totals
- **Sessions held** (`heldSessions`, the template's `AG1`) = the number of official sessions in the month.
- **مجموع حضور** = the number of sessions marked `ح`.
- **Excel percentage (the form's own formula)** = `مجموع حضور ÷ AG1`. If `AG1 = 0` the cell is left empty rather than showing a division error.
- A per-member rate, present ÷ (present + absent), is also available (`memberRate`) for in-app statistics. The Excel export uses the form formula above.
- **Expected sessions** (configured, for example 12) is used for planning only. If held + planned ≠ expected, the report shows a Persian warning with the breakdown: scheduled, تعطیل, فوق‌العاده.

## 7. Determinism
`computePeriod` has no clock and no I/O. The caller passes `today`. The same schedules, overrides, presences, and roster always give the same result, regardless of when the app ran or how often reconciliation ran.

Member order is exactly the order passed in. The report loader sorts the roster with Persian alphabetical collation (`PersianCollation.compare`) and falls back to the user id as a stable tie-breaker.
