import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';

/// Hardware availability status reported by the device.
enum NfcAvailability { available, disabled, unsupported }

/// Events emitted while an NFC reader session is active.
sealed class NfcScanEvent {
  const NfcScanEvent();
}

/// A physical NFC tag was read and its UID was normalized.
final class NfcTagDiscovered extends NfcScanEvent {
  const NfcTagDiscovered(this.canonicalUid);

  final String canonicalUid;
}

/// A recoverable error occurred while listening for tags.
final class NfcScanError extends NfcScanEvent {
  const NfcScanError(this.failure);

  final NfcFailure failure;
}

/// Platform-agnostic abstraction over NFC tag reading.
abstract interface class NfcService {
  /// Checks whether NFC hardware exists and is enabled.
  Future<Result<NfcAvailability>> checkAvailability();

  /// Starts listening for NFC tags and emits [NfcScanEvent]s.
  ///
  /// The caller must cancel the returned subscription or call [stopSession]
  /// when leaving the scanner screen.
  Stream<NfcScanEvent> startSession({String? iosAlertMessage});

  /// Stops any active NFC reader session safely.
  Future<void> stopSession({String? iosAlertMessage, String? iosErrorMessage});
}
