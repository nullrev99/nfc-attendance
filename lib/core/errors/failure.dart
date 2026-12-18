/// A *recoverable*, expected error that the UI is able to present to the user.
///
/// Failures are values, not thrown exceptions: use cases return
/// `Result<T>` (see `result.dart`) so that every failure path is explicit and
/// verified by the compiler. Only truly unexpected programming errors are
/// allowed to escape as exceptions (and are wrapped into
/// [UnexpectedFailure] at the boundary).
sealed class Failure implements Exception {
  const Failure(this.message, {this.cause, this.stackTrace});

  /// A short, already-localized (Persian) message safe to show in the UI.
  final String message;

  /// The original error, kept for logging/diagnostics.
  final Object? cause;

  /// Stack trace of [cause], kept for logging/diagnostics.
  final StackTrace? stackTrace;

  @override
  String toString() => '$runtimeType(message: $message, cause: $cause)';
}

/// The local database could not be read/written.
final class DatabaseFailure extends Failure {
  const DatabaseFailure(super.message, {super.cause, super.stackTrace});
}

/// A requested row does not exist (e.g. a deleted user).
final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message);
}

/// User input failed validation. [fieldErrors] maps a form field key to a
/// localized error message so the form can render errors inline.
final class ValidationFailure extends Failure {
  const ValidationFailure(
    this.fieldErrors, {
    String message = 'اطلاعات وارد شده معتبر نیست.',
  }) : super(message);

  final Map<String, String> fieldErrors;
}

/// Why an NFC operation could not be completed.
enum NfcFailureKind {
  /// The device has no NFC hardware.
  unsupported,

  /// NFC is turned off in the system settings.
  disabled,

  /// The user denied the NFC permission (iOS).
  permissionDenied,

  /// A session was already running, or could not be started.
  sessionError,

  /// The card was removed before it could be read.
  tagLost,

  /// The tag is not a supported technology, or has no readable UID.
  unsupportedTag,

  /// Anything else reported by the platform.
  unknown,
}

/// An NFC read/availability problem. [kind] lets the UI offer the correct
/// action (e.g. open system settings when NFC is disabled).
final class NfcFailure extends Failure {
  const NfcFailure(this.kind, super.message, {super.cause, super.stackTrace});

  final NfcFailureKind kind;
}

enum LicenseFailureKind {
  invalidCode,
  invalidSignature,
  wrongDevice,
  expired,
  clockRollback,
  storage,
  ownerKey,
  unsupported,
}

/// An offline license verification, activation, or secure-storage problem.
final class LicenseFailure extends Failure {
  const LicenseFailure(
    super.message, {
    this.kind = LicenseFailureKind.invalidCode,
  });

  final LicenseFailureKind kind;
}

/// Building, writing or sharing the Excel report failed.
final class ExportFailure extends Failure {
  const ExportFailure(super.message, {super.cause, super.stackTrace});
}

/// A defensive fallback for anything that was not anticipated.
final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([
    super.message = 'خطای غیرمنتظره‌ای رخ داد. لطفاً دوباره تلاش کنید.',
    Object? cause,
    StackTrace? stackTrace,
  ]) : super(cause: cause, stackTrace: stackTrace);
}
