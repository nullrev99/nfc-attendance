import 'dart:typed_data';

import 'package:nfc_attendance/features/attendance/data/nfc_platform.dart';
import 'package:nfc_attendance/features/attendance/domain/nfc_service.dart';

/// A fake reader with one global session, like the real platform.
final class FakeNfcPlatform implements NfcPlatform {
  NfcAvailability state = NfcAvailability.available;
  bool open = false;
  int starts = 0;
  int stops = 0;
  Duration startDelay = Duration.zero;
  Object? startError;
  void Function(Uint8List? id)? _onTag;
  void Function(NfcPlatformError error)? _onError;
  final List<String> log = <String>[];

  set available(bool v) =>
      state = v ? NfcAvailability.available : NfcAvailability.disabled;

  @override
  Future<NfcAvailability> availability() async => state;

  @override
  Future<void> startSession({
    required String alertMessage,
    required void Function(Uint8List? id) onTag,
    required void Function(NfcPlatformError error) onError,
  }) async {
    if (startDelay > Duration.zero) await Future<void>.delayed(startDelay);
    if (startError != null) throw startError!;
    starts++;
    open = true;
    _onTag = onTag;
    _onError = onError;
    log.add('start');
  }

  @override
  Future<void> stopSession({String? alertMessage, String? errorMessage}) async {
    stops++;
    open = false;
    _onTag = null;
    log.add('stop');
  }

  Future<void> tap(List<int> id) async => _onTag?.call(Uint8List.fromList(id));

  Future<void> tapUnreadable() async => _onTag?.call(null);

  Future<void> error(NfcPlatformError type) async => _onError?.call(type);
}
