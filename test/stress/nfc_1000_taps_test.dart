import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/database/app_database.dart';
import 'package:nfc_attendance/features/attendance/data/drift_attendance_repository.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_scan_queue.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_service.dart';
import 'package:nfc_attendance/features/users/data/drift_users_repository.dart';

import '../support/fake_nfc_platform.dart';

/// 1000 simulated card taps through the whole pipeline the scanner uses:
/// reader (fake platform) → NfcManagerService → NfcScanQueue → SQLite file.
/// Real cards on a real phone are on the manual checklist; this proves the
/// software path neither hangs, loses, nor double-counts a tap.
void main() {
  late Directory dir;
  late AppDatabase db;
  late int profileId;
  late DriftAttendanceRepository attendance;
  const int members = 300;
  const int inactive = 10; // the last ten members are deactivated
  final DateTime seededAt = DateTime(2026, 11, 1, 9);

  List<int> bytesOf(int i) {
    final int v = 0x04000000 + i;
    return <int>[(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
  }

  String uidOf(int i) => NfcManagerService.canonicalUidOf(bytesOf(i))!;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('nfc_stress_');
    db = AppDatabase.forTesting(NativeDatabase(File('${dir.path}/s.sqlite')));
    profileId = (await db.select(db.profiles).getSingle()).id;
    final DriftUsersRepository users = DriftUsersRepository(
      db,
      clock: () => seededAt,
    );
    attendance = DriftAttendanceRepository(db);
    for (int i = 0; i < members; i++) {
      final int id = (await users.createUser(
        profileId: profileId,
        fullName: 'ورزشکار ${i.toString().padLeft(3, '0')}',
        ageGroup: 'زیر ۱۲ سال',
        sport: 'فوتبال',
      )).valueOrNull!;
      await users.assignCard(userId: id, rawUid: uidOf(i));
      if (i >= members - inactive) {
        await (db.update(db.users)..where((t) => t.id.equals(id))).write(
          const UsersCompanion(isActive: Value(false)),
        );
      }
    }
  });

  tearDownAll(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test('1000 consecutive taps: no hang, no loss, no double count', () async {
    final Random rnd = Random(1405); // fixed seed: the run is repeatable
    final DateTime start = DateTime(2026, 11, 25, 16);
    DateTime now = start;

    final FakeNfcPlatform platform = FakeNfcPlatform();
    final NfcManagerService service = NfcManagerService(platform: platform);
    final NfcScanQueue queue = NfcScanQueue(
      clock: () => now,
      processor: (String uid) =>
          attendance.checkInByCardUid(uid, profileId: profileId, now: now),
    );
    final List<ProcessedScanEvent> processed = <ProcessedScanEvent>[];
    final StreamSubscription<ProcessedScanEvent> qSub = queue.events.listen(
      processed.add,
    );
    final Map<ScanEnqueueResult, int> enqueue = <ScanEnqueueResult, int>{};
    final List<String> readerErrors = <String>[];
    final StreamSubscription<NfcScanEvent> nSub = service.startSession().listen(
      (NfcScanEvent e) {
        switch (e) {
          case NfcTagDiscovered(canonicalUid: final String uid):
            final ScanEnqueueResult r = queue.enqueueScan(uid);
            enqueue[r] = (enqueue[r] ?? 0) + 1;
          case NfcScanError(:final failure):
            readerErrors.add(failure.message);
        }
      },
    );
    await Future<void>.delayed(Duration.zero);
    expect(platform.open, isTrue);

    // Independent model of what must happen.
    final Set<int> presentActive = <int>{};
    int expectQueued = 0, expectDebounced = 0, expectUnknown = 0;
    int expectAlready = 0, expectInactive = 0, expectUnreadable = 0;
    final Map<int, DateTime> lastAccepted = <int, DateTime>{};
    final List<int> latencyUs = <int>[];
    final int rssBefore = ProcessInfo.currentRss;
    final Stopwatch total = Stopwatch()..start();

    for (int tap = 0; tap < 1000; tap++) {
      // A line of people: 0.4 s to 2.5 s between taps.
      now = now.add(Duration(milliseconds: 400 + rnd.nextInt(2100)));
      final int roll = rnd.nextInt(100);
      final Stopwatch one = Stopwatch()..start();
      if (roll < 3) {
        expectUnreadable++;
        await platform.tapUnreadable();
        await Future<void>.delayed(Duration.zero);
        continue;
      }
      int card;
      if (roll < 8) {
        card = 5000 + rnd.nextInt(50); // never registered
      } else if (roll < 18 && lastAccepted.isNotEmpty) {
        card = lastAccepted.keys.last; // same card again, often a bounce
      } else {
        card = rnd.nextInt(members);
      }
      final DateTime? seen = lastAccepted[card];
      if (seen != null &&
          now.difference(seen) < const Duration(milliseconds: 1500)) {
        expectDebounced++;
      } else {
        expectQueued++;
        lastAccepted.remove(card);
        lastAccepted[card] = now;
        if (card >= 5000) {
          expectUnknown++;
        } else if (card >= members - inactive) {
          expectInactive++;
        } else if (!presentActive.add(card)) {
          expectAlready++;
        }
      }
      final int seenBefore = enqueue.values.fold(0, (int a, int b) => a + b);
      await platform.tap(bytesOf(card));
      // Wait until the tap reached the queue and everything queued is done,
      // as the scanner would between real taps.
      while (enqueue.values.fold(0, (int a, int b) => a + b) == seenBefore ||
          processed.length < (enqueue[ScanEnqueueResult.queued] ?? 0)) {
        await Future<void>.delayed(Duration.zero);
        if (one.elapsed > const Duration(seconds: 5)) {
          fail(
            'tap $tap did not finish within 5 s (hang) card=$card '
            'enq=$enqueue processed=${processed.length}',
          );
        }
      }
      one.stop();
      latencyUs.add(one.elapsedMicroseconds);
      expect(queue.rememberedCardCount, lessThan(80));
    }
    total.stop();

    await nSub.cancel();
    await qSub.cancel();
    await queue.dispose();
    expect(platform.open, isFalse, reason: 'session closed after the run');
    expect(queue.enqueueScan(uidOf(1)), ScanEnqueueResult.disposed);

    final Iterable<CheckInOutcome> outcomes = processed
        .whereType<ProcessedScanOutcome>()
        .map((ProcessedScanOutcome e) => e.outcome);
    final List<AttendanceRecord> rows = await (db.select(
      db.attendanceRecords,
    )..where((t) => t.dateOnly.equals('2026-11-25'))).get();

    expect(readerErrors, hasLength(expectUnreadable));
    expect(enqueue[ScanEnqueueResult.queued] ?? 0, expectQueued);
    expect(enqueue[ScanEnqueueResult.duplicate] ?? 0, expectDebounced);
    expect(enqueue[ScanEnqueueResult.queueFull] ?? 0, 0);
    expect(processed, hasLength(expectQueued), reason: 'no tap lost');
    expect(processed.whereType<ProcessedScanError>(), isEmpty);
    expect(
      outcomes.whereType<CheckInSuccess>(),
      hasLength(presentActive.length),
    );
    expect(
      outcomes.whereType<CheckInAlreadyCheckedIn>(),
      hasLength(expectAlready),
    );
    expect(outcomes.whereType<CheckInUnknownCard>(), hasLength(expectUnknown));
    expect(
      outcomes.whereType<CheckInUserInactive>(),
      hasLength(expectInactive),
    );
    expect(rows, hasLength(presentActive.length), reason: 'one row per member');
    expect(
      rows.map((AttendanceRecord r) => r.userId).toSet(),
      hasLength(rows.length),
    );

    latencyUs.sort();
    final int rssGrowthMb = (ProcessInfo.currentRss - rssBefore) ~/ (1 << 20);
    // ignore: avoid_print
    print(
      'STRESS 1000 taps: ${total.elapsedMilliseconds} ms total, '
      'tap median ${latencyUs[latencyUs.length ~/ 2] / 1000} ms, '
      'worst ${latencyUs.last / 1000} ms, present ${presentActive.length}, '
      'already $expectAlready, debounced $expectDebounced, '
      'unknown $expectUnknown, inactive $expectInactive, '
      'unreadable $expectUnreadable, RSS +$rssGrowthMb MB',
    );
    expect(latencyUs.last, lessThan(500 * 1000));
    expect(total.elapsed, lessThan(const Duration(seconds: 60)));
    expect(rssGrowthMb, lessThan(64));
  });

  test(
    '1000 taps in one burst: every tap queued or refused, none lost',
    () async {
      DateTime now = DateTime(2026, 11, 26, 16);
      final NfcScanQueue queue = NfcScanQueue(
        clock: () => now,
        processor: (String uid) =>
            attendance.checkInByCardUid(uid, profileId: profileId, now: now),
      );
      final List<ProcessedScanEvent> processed = <ProcessedScanEvent>[];
      final StreamSubscription<ProcessedScanEvent> sub = queue.events.listen(
        processed.add,
      );
      final Map<ScanEnqueueResult, int> r = <ScanEnqueueResult, int>{};
      final Stopwatch s = Stopwatch()..start();
      for (int tap = 0; tap < 1000; tap++) {
        now = now.add(const Duration(milliseconds: 5)); // far faster than hands
        final ScanEnqueueResult res = queue.enqueueScan(uidOf(tap % members));
        r[res] = (r[res] ?? 0) + 1;
        expect(queue.pendingCount, lessThanOrEqualTo(queue.maxPending));
      }
      while (queue.isBusy || queue.pendingCount > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (s.elapsed > const Duration(seconds: 30)) fail('queue hung');
      }
      s.stop();
      await sub.cancel();
      await queue.dispose();

      final int queued = r[ScanEnqueueResult.queued] ?? 0;
      expect(
        queued +
            (r[ScanEnqueueResult.duplicate] ?? 0) +
            (r[ScanEnqueueResult.queueFull] ?? 0),
        1000,
      );
      expect(
        processed,
        hasLength(queued),
        reason: 'every queued tap processed',
      );
      expect(processed.whereType<ProcessedScanError>(), isEmpty);
      final int successes = processed
          .whereType<ProcessedScanOutcome>()
          .where((ProcessedScanOutcome e) => e.outcome is CheckInSuccess)
          .length;
      final List<AttendanceRecord> rows = await (db.select(
        db.attendanceRecords,
      )..where((t) => t.dateOnly.equals('2026-11-26'))).get();
      expect(rows, hasLength(successes));
      expect(
        rows.map((AttendanceRecord x) => x.userId).toSet(),
        hasLength(rows.length),
      );
      // ignore: avoid_print
      print(
        'STRESS burst: $r, processed ${processed.length}, rows ${rows.length}, ${s.elapsedMilliseconds} ms',
      );
    },
  );
}
