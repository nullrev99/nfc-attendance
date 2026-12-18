import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/core/errors/result.dart';
import 'package:nfc_attendance/features/attendance/domain/attendance_entity.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_scan_queue.dart';
import 'package:nfc_attendance/features/users/domain/user_entity.dart';

void main() {
  UserEntity makeUser(int id) => UserEntity(
    id: id,
    profileId: 1,
    fullName: 'بازیکن $id',
    ageGroup: 'بزرگسال',
    sport: 'فوتبال',
    isActive: true,
    createdAt: DateTime(2026, 1, 1),
  );

  group('NfcScanQueue', () {
    test(
      'processes 10 rapid consecutive distinct cards without dropping any',
      () async {
        final List<String> processedOrder = <String>[];
        final DateTime fakeNow = DateTime(2026, 11, 26, 10, 0, 0);

        final NfcScanQueue queue = NfcScanQueue(
          clock: () => fakeNow,
          processor: (String uid) async {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            processedOrder.add(uid);
            return Result<CheckInOutcome>.success(
              CheckInSuccess(
                user: makeUser(processedOrder.length),
                checkInTime: fakeNow,
                formattedUid: uid,
              ),
            );
          },
        );
        addTearDown(queue.dispose);

        final List<ProcessedScanEvent> events = <ProcessedScanEvent>[];
        final StreamSubscription<ProcessedScanEvent> sub = queue.events.listen(
          events.add,
        );
        addTearDown(sub.cancel);

        for (int i = 1; i <= 10; i++) {
          final String uid = 'AA00000${i.toRadixString(16).toUpperCase()}';
          expect(queue.enqueue(uid), isTrue);
        }

        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(processedOrder.length, 10);
        expect(events.length, 10);
        expect(events.every((e) => e is ProcessedScanOutcome), isTrue);
      },
    );

    test(
      'coalesces rapid RF bounce of the exact same UID within debounce',
      () async {
        DateTime fakeNow = DateTime(2026, 11, 26, 10, 0, 0);
        int calls = 0;

        final NfcScanQueue queue = NfcScanQueue(
          clock: () => fakeNow,
          hardwareDebounce: const Duration(milliseconds: 1500),
          processor: (String uid) async {
            calls++;
            return Result<CheckInOutcome>.success(
              CheckInSuccess(
                user: makeUser(1),
                checkInTime: fakeNow,
                formattedUid: uid,
              ),
            );
          },
        );
        addTearDown(queue.dispose);

        expect(queue.enqueue('D42788CE'), isTrue);
        fakeNow = fakeNow.add(const Duration(milliseconds: 400));
        expect(queue.enqueue('D42788CE'), isFalse);

        fakeNow = fakeNow.add(const Duration(milliseconds: 1200));
        expect(queue.enqueue('D42788CE'), isTrue);

        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(calls, 2);
      },
    );

    test(
      'recovers from processor errors and continues draining subsequent cards',
      () async {
        int step = 0;
        final NfcScanQueue queue = NfcScanQueue(
          processor: (String uid) async {
            step++;
            if (step == 1) {
              return const Result<CheckInOutcome>.failure(
                DatabaseFailure('خطای موقت'),
              );
            }
            return Result<CheckInOutcome>.success(
              CheckInSuccess(
                user: makeUser(2),
                checkInTime: DateTime(2026, 11, 26),
                formattedUid: uid,
              ),
            );
          },
        );
        addTearDown(queue.dispose);

        final List<ProcessedScanEvent> events = <ProcessedScanEvent>[];
        final StreamSubscription<ProcessedScanEvent> sub = queue.events.listen(
          events.add,
        );
        addTearDown(sub.cancel);

        queue.enqueue('11223344');
        queue.enqueue('55667788');
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(events.length, 2);
        expect(events[0], isA<ProcessedScanError>());
        expect(events[1], isA<ProcessedScanOutcome>());
      },
    );
  });

  group('hardening', () {
    test(
      '30 rapid distinct taps: none lost, none duplicated, in order',
      () async {
        final List<String> processed = <String>[];
        final NfcScanQueue queue = NfcScanQueue(
          processor: (String uid) async {
            await Future<void>.delayed(const Duration(milliseconds: 2));
            processed.add(uid);
            return const Result<CheckInOutcome>.failure(NotFoundFailure('x'));
          },
        );
        final List<String> uids = List<String>.generate(
          30,
          (int i) => (0x10000000 + i).toRadixString(16).toUpperCase(),
        );
        for (final String u in uids) {
          expect(queue.enqueueScan(u), ScanEnqueueResult.queued);
          // The same physical tap reported twice by the reader.
          expect(queue.enqueueScan(u), ScanEnqueueResult.duplicate);
        }
        final List<ProcessedScanEvent> events = await queue.events
            .take(30)
            .toList();
        expect(processed, uids);
        expect(events.map((ProcessedScanEvent e) => e.uid), uids);
        expect(queue.pendingCount, 0);
        await queue.dispose();
      },
    );

    test('back-pressure refuses taps beyond the limit and recovers', () async {
      final Completer<void> gate = Completer<void>();
      final NfcScanQueue queue = NfcScanQueue(
        maxPending: 3,
        processor: (String uid) async {
          await gate.future;
          return const Result<CheckInOutcome>.failure(NotFoundFailure('x'));
        },
      );
      expect(queue.enqueueScan('A0000001'), ScanEnqueueResult.queued);
      await Future<void>.delayed(Duration.zero); // first one is now in flight
      expect(queue.enqueueScan('A0000002'), ScanEnqueueResult.queued);
      expect(queue.enqueueScan('A0000003'), ScanEnqueueResult.queued);
      expect(queue.enqueueScan('A0000004'), ScanEnqueueResult.queued);
      expect(queue.enqueueScan('A0000005'), ScanEnqueueResult.queueFull);
      expect(queue.pendingCount, 3);
      final Future<List<ProcessedScanEvent>> done = queue.events
          .take(4)
          .toList();
      gate.complete();
      await done;
      // The refused card is not treated as a duplicate: it can be tapped again.
      expect(queue.enqueueScan('A0000005'), ScanEnqueueResult.queued);
      await queue.events.first;
      await queue.dispose();
    });

    test('dispose while processing: no event after close, no throw', () async {
      final Completer<void> gate = Completer<void>();
      final NfcScanQueue queue = NfcScanQueue(
        processor: (String uid) async {
          await gate.future;
          return const Result<CheckInOutcome>.failure(NotFoundFailure('x'));
        },
      );
      queue.enqueueScan('B0000001');
      queue.enqueueScan('B0000002');
      await Future<void>.delayed(Duration.zero);
      await queue.dispose();
      gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(queue.enqueueScan('B0000003'), ScanEnqueueResult.disposed);
      await queue.dispose(); // idempotent
    });

    test(
      'a throwing processor becomes an error event and the queue goes on',
      () async {
        int n = 0;
        final NfcScanQueue queue = NfcScanQueue(
          processor: (String uid) async {
            if (n++ == 0) throw StateError('db');
            return const Result<CheckInOutcome>.failure(NotFoundFailure('x'));
          },
        );
        queue.enqueueScan('C0000001');
        queue.enqueueScan('C0000002');
        final List<ProcessedScanEvent> ev = await queue.events.take(2).toList();
        expect(ev.first, isA<ProcessedScanError>());
        expect(ev.last.uid, 'C0000002');
        await queue.dispose();
      },
    );
  });
}
