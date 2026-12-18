import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/utils/card_uid.dart';
import '../domain/nfc_service.dart';
import 'nfc_platform.dart';

final Provider<NfcService> nfcServiceProvider = Provider<NfcService>((ref) {
  return NfcManagerService();
});

/// Hardware-backed [NfcService] using `nfc_manager`.
///
/// The platform has one global reader session. Every start and stop is run
/// one after another on [_ops], and each stream remembers the session it
/// opened, so a late stop from a stream that was already replaced (for
/// example after the app was paused and resumed quickly) can never close the
/// newer session. That race used to leave the scanner silent.
final class NfcManagerService implements NfcService {
  NfcManagerService({NfcPlatform platform = const NfcManagerPlatform()})
    : _platform = platform;

  final NfcPlatform _platform;

  Future<void> _ops = Future<void>.value();
  int _generation = 0;

  /// Session currently open on the platform, or `null`.
  int? _openSession;

  /// For tests and diagnostics: whether a reader session is open.
  bool get hasOpenSession => _openSession != null;

  static const String disabledMessage =
      'NFC گوشی خاموش است. از تنظیمات گوشی NFC را روشن کنید و به این صفحه برگردید.';

  Future<T> _serial<T>(Future<T> Function() op) {
    final Future<T> next = _ops.then((_) => op());
    _ops = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  static const String unsupportedMessage =
      'این گوشی NFC ندارد؛ برای ثبت حضور با کارت، گوشی دارای NFC لازم است.';

  @override
  Future<Result<NfcAvailability>> checkAvailability() async {
    try {
      return Result<NfcAvailability>.success(await _platform.availability());
    } catch (error, stackTrace) {
      return Result<NfcAvailability>.failure(
        NfcFailure(
          NfcFailureKind.unknown,
          'وضعیت NFC قابل بررسی نیست. برنامه را ببندید و دوباره باز کنید.',
          cause: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  @override
  Stream<NfcScanEvent> startSession({String? iosAlertMessage}) {
    late final StreamController<NfcScanEvent> controller;
    final int session = ++_generation;
    bool active = true;

    void emit(NfcScanEvent e) {
      if (active && !controller.isClosed) controller.add(e);
    }

    controller = StreamController<NfcScanEvent>(
      onListen: () {
        unawaited(
          _serial<void>(() async {
            if (!active) return;
            try {
              final NfcAvailability availability = await _platform
                  .availability();
              if (availability != NfcAvailability.available) {
                emit(
                  NfcScanError(
                    availability == NfcAvailability.unsupported
                        ? const NfcFailure(
                            NfcFailureKind.unsupported,
                            unsupportedMessage,
                          )
                        : const NfcFailure(
                            NfcFailureKind.disabled,
                            disabledMessage,
                          ),
                  ),
                );
                return;
              }
              if (!active) return;
              if (_openSession != null) {
                await _safeStop();
              }
              _openSession = session;
              await _platform.startSession(
                alertMessage:
                    iosAlertMessage ?? 'کارت NFC را به پشت گوشی نزدیک کنید',
                onTag: (Uint8List? id) {
                  if (!active || _openSession != session) return;
                  final String? uid = canonicalUidOf(id);
                  emit(
                    uid == null
                        ? const NfcScanError(
                            NfcFailure(
                              NfcFailureKind.unsupportedTag,
                              'شناسه‌ی این کارت خوانده نشد. کارت دیگری امتحان کنید یا کارت را صاف پشت گوشی بگیرید.',
                            ),
                          )
                        : NfcTagDiscovered(uid),
                  );
                },
                onError: (NfcPlatformError error) {
                  if (!active || _openSession != session) return;
                  emit(NfcScanError(_mapNfcError(error)));
                },
              );
            } catch (error, stackTrace) {
              if (_openSession == session) _openSession = null;
              emit(
                NfcScanError(
                  NfcFailure(
                    NfcFailureKind.sessionError,
                    'اسکنر NFC روشن نشد. از صفحه خارج شوید و دوباره وارد شوید.',
                    cause: error,
                    stackTrace: stackTrace,
                  ),
                ),
              );
            }
          }),
        );
      },
      onCancel: () {
        active = false;
        // Only close the platform session if it is still ours.
        return _serial<void>(() async {
          if (_openSession == session) await _safeStop();
        });
      },
    );

    return controller.stream;
  }

  @override
  Future<void> stopSession({String? iosAlertMessage, String? iosErrorMessage}) {
    return _serial<void>(
      () => _safeStop(
        alertMessage: iosAlertMessage,
        errorMessage: iosErrorMessage,
      ),
    );
  }

  Future<void> _safeStop({String? alertMessage, String? errorMessage}) async {
    _openSession = null;
    try {
      await _platform.stopSession(
        alertMessage: alertMessage,
        errorMessage: errorMessage,
      );
    } catch (_) {
      // Already stopped, or the tag was removed: nothing to undo.
    }
  }

  /// Hex of the identifier bytes, normalized; `null` when there are none.
  static String? canonicalUidOf(List<int>? bytes) {
    if (bytes == null || bytes.isEmpty) return null;
    final String hex = bytes
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return CardUid.normalize(hex);
  }

  NfcFailure _mapNfcError(NfcPlatformError error) {
    return switch (error) {
      NfcPlatformError.timeout => const NfcFailure(
        NfcFailureKind.tagLost,
        'زمان اسکن تمام شد. کارت را دوباره به پشت گوشی نزدیک کنید.',
      ),
      NfcPlatformError.busy => const NfcFailure(
        NfcFailureKind.sessionError,
        'سنسور NFC مشغول است. چند ثانیه صبر کنید و دوباره کارت بزنید.',
      ),
      NfcPlatformError.canceled => const NfcFailure(
        NfcFailureKind.permissionDenied,
        'اسکن لغو شد. برای ادامه دوباره وارد صفحه‌ی اسکن شوید.',
      ),
      NfcPlatformError.unknown => const NfcFailure(
        NfcFailureKind.unknown,
        'خطا در ارتباط با کارت NFC. کارت را ثابت نگه دارید.',
      ),
    };
  }
}
