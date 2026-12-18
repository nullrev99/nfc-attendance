import 'dart:typed_data';

import 'package:nfc_manager/nfc_manager.dart' as nm;
import 'package:nfc_manager/nfc_manager_android.dart' as nma;
import 'package:nfc_manager/nfc_manager_ios.dart' as nmi;

import '../domain/nfc_service.dart';

/// Why the platform reader reported an error.
enum NfcPlatformError { timeout, busy, canceled, unknown }

/// The few `nfc_manager` calls the app uses, behind an interface so the
/// session logic can be tested without hardware. Tags arrive as their raw
/// identifier bytes (`null` when the tag exposes none).
abstract interface class NfcPlatform {
  Future<NfcAvailability> availability();

  Future<void> startSession({
    required String alertMessage,
    required void Function(Uint8List? id) onTag,
    required void Function(NfcPlatformError error) onError,
  });

  Future<void> stopSession({String? alertMessage, String? errorMessage});
}

/// `nfc_manager` 4.x.
final class NfcManagerPlatform implements NfcPlatform {
  const NfcManagerPlatform();

  @override
  Future<NfcAvailability> availability() async {
    return switch (await nm.NfcManager.instance.checkAvailability()) {
      nm.NfcAvailability.enabled => NfcAvailability.available,
      nm.NfcAvailability.disabled => NfcAvailability.disabled,
      nm.NfcAvailability.unsupported => NfcAvailability.unsupported,
    };
  }

  @override
  Future<void> startSession({
    required String alertMessage,
    required void Function(Uint8List? id) onTag,
    required void Function(NfcPlatformError error) onError,
  }) {
    return nm.NfcManager.instance.startSession(
      pollingOptions: nm.NfcPollingOption.values.toSet(),
      alertMessageIos: alertMessage,
      // Keep the reader open for the whole check-in session (iOS).
      invalidateAfterFirstReadIos: false,
      onDiscovered: (nm.NfcTag tag) => onTag(identifierOf(tag)),
      onSessionErrorIos: (nmi.NfcReaderSessionErrorIos e) => onError(switch (e
          .code) {
        nmi
            .NfcReaderErrorCodeIos
            .readerSessionInvalidationErrorSessionTimeout =>
          NfcPlatformError.timeout,
        nmi.NfcReaderErrorCodeIos.readerSessionInvalidationErrorSystemIsBusy =>
          NfcPlatformError.busy,
        nmi.NfcReaderErrorCodeIos.readerSessionInvalidationErrorUserCanceled =>
          NfcPlatformError.canceled,
        _ => NfcPlatformError.unknown,
      }),
    );
  }

  @override
  Future<void> stopSession({String? alertMessage, String? errorMessage}) {
    return nm.NfcManager.instance.stopSession(
      alertMessageIos: alertMessage,
      errorMessageIos: errorMessage,
    );
  }

  /// The tag's hardware identifier, on Android or iOS.
  static Uint8List? identifierOf(nm.NfcTag tag) {
    final nma.NfcTagAndroid? android = nma.NfcTagAndroid.from(tag);
    if (android != null) return android.id;
    return nmi.MiFareIos.from(tag)?.identifier ??
        nmi.Iso7816Ios.from(tag)?.identifier ??
        nmi.Iso15693Ios.from(tag)?.identifier ??
        nmi.FeliCaIos.from(tag)?.currentIDm;
  }
}
