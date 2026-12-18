import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nfc_attendance/core/errors/failure.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_manager_service.dart';
import 'package:nfc_attendance/features/attendance/data/nfc_platform.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_service.dart';

import '../../support/fake_nfc_platform.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late FakeNfcPlatform platform;
  late NfcManagerService service;

  setUp(() {
    platform = FakeNfcPlatform();
    service = NfcManagerService(platform: platform);
  });

  test('a tap becomes a normalized UID; cancel closes the session', () async {
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      events.add,
    );
    await settle();
    expect(platform.open, isTrue);
    await platform.tap(<int>[0xD4, 0x27, 0x88, 0xCE]);
    expect((events.single as NfcTagDiscovered).canonicalUid, 'D42788CE');
    await sub.cancel();
    expect(platform.open, isFalse);
    expect(platform.log, <String>['start', 'stop']);
  });

  test('NFC off: a Persian error that says what to do, no session', () async {
    platform.available = false;
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      events.add,
    );
    await settle();
    final NfcFailure f = (events.single as NfcScanError).failure;
    expect(f.kind, NfcFailureKind.disabled);
    expect(f.message, contains('تنظیمات'));
    expect(platform.starts, 0);
    await sub.cancel();
  });

  test('recovers after NFC is turned off and on again', () async {
    platform.available = false;
    StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      (_) {},
    );
    await settle();
    await sub.cancel();
    platform.available = true;
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    sub = service.startSession().listen(events.add);
    await settle();
    await platform.tap(<int>[1, 2, 3, 4]);
    expect(events.whereType<NfcTagDiscovered>(), hasLength(1));
    await sub.cancel();
  });

  test('late stop of a replaced session never closes the new one', () async {
    // Pause/resume race: the old stream is cancelled while the new one
    // starts. Before the fix the old stop arrived last and killed the reader.
    platform.startDelay = const Duration(milliseconds: 20);
    final StreamSubscription<NfcScanEvent> first = service
        .startSession()
        .listen((_) {});
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> second = service
        .startSession()
        .listen(events.add);
    unawaited(first.cancel());
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(platform.open, isTrue);
    expect(service.hasOpenSession, isTrue);
    await platform.tap(<int>[9, 9, 9, 9]);
    expect(events.whereType<NfcTagDiscovered>(), hasLength(1));
    await second.cancel();
    expect(platform.open, isFalse);
  });

  test('cancel before the start finished still stops the reader', () async {
    platform.startDelay = const Duration(milliseconds: 30);
    final StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      (_) {},
    );
    await Future<void>.delayed(const Duration(milliseconds: 1));
    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(platform.open, isFalse);
  });

  test('1000 rapid open/close cycles leave a consistent reader', () async {
    for (int i = 0; i < 1000; i++) {
      final StreamSubscription<NfcScanEvent> sub = service
          .startSession()
          .listen((_) {});
      if (i.isEven) await settle();
      unawaited(sub.cancel());
    }
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> last = service.startSession().listen(
      events.add,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(platform.open, isTrue);
    await platform.tap(<int>[7, 7, 7, 7]);
    expect(events.whereType<NfcTagDiscovered>(), hasLength(1));
    await last.cancel();
    expect(platform.open, isFalse);
    expect(platform.starts, platform.stops);
  });

  test(
    'unreadable tag and platform errors are reported, session survives',
    () async {
      final List<NfcScanEvent> events = <NfcScanEvent>[];
      final StreamSubscription<NfcScanEvent> sub = service
          .startSession()
          .listen(events.add);
      await settle();
      await platform.tapUnreadable();
      await platform.error(NfcPlatformError.busy);
      await platform.tap(<int>[1, 1, 1, 1]);
      expect(
        (events[0] as NfcScanError).failure.kind,
        NfcFailureKind.unsupportedTag,
      );
      expect((events[1] as NfcScanError).failure.message, contains('صبر کنید'));
      expect(events[2], isA<NfcTagDiscovered>());
      await sub.cancel();
    },
  );

  test('no NFC hardware: says so, never starts', () async {
    platform.state = NfcAvailability.unsupported;
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      events.add,
    );
    await settle();
    expect(
      (events.single as NfcScanError).failure.kind,
      NfcFailureKind.unsupported,
    );
    expect(platform.starts, 0);
    await sub.cancel();
  });

  test('identifier bytes become the canonical UID', () {
    expect(
      NfcManagerService.canonicalUidOf(<int>[0x04, 0xA1, 0xB2, 0xC3]),
      '04A1B2C3',
    );
    expect(NfcManagerService.canonicalUidOf(<int>[]), isNull);
    expect(NfcManagerService.canonicalUidOf(null), isNull);
  });

  test('a failing start is an error event, never a crash', () async {
    platform.startError = StateError('boom');
    final List<NfcScanEvent> events = <NfcScanEvent>[];
    final StreamSubscription<NfcScanEvent> sub = service.startSession().listen(
      events.add,
    );
    await settle();
    expect(
      (events.single as NfcScanError).failure.kind,
      NfcFailureKind.sessionError,
    );
    expect(service.hasOpenSession, isFalse);
    await sub.cancel();
  });
}
