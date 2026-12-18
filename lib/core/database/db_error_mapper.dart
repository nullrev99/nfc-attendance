import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../errors/failure.dart';

/// Maps low-level Drift/SQLite exceptions to localized domain [Failure]s.
Failure mapDatabaseError(Object error, StackTrace stackTrace) {
  if (error is InvalidDataException) {
    return const ValidationFailure(
      <String, String>{},
      message: 'مقادیر وارد شده با ساختار پایگاه داده مطابقت ندارد.',
    );
  }

  if (error is SqliteException) {
    // SQLite extended result code 2067 = SQLITE_CONSTRAINT_UNIQUE
    // SQLite primary result code 19 = SQLITE_CONSTRAINT
    if (error.extendedResultCode == 2067 ||
        error.resultCode == 19 &&
            error.message.toLowerCase().contains('unique')) {
      return DatabaseFailure(
        'این مقدار قبلاً در سیستم ثبت شده است.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error.extendedResultCode == 787) {
      return DatabaseFailure(
        'ارجاع به رکورد نامعتبر در پایگاه داده رخ داد.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return DatabaseFailure(
      'خطا در خواندن یا نوشتن پایگاه داده.',
      cause: error,
      stackTrace: stackTrace,
    );
  }

  return DatabaseFailure(
    'خطای غیرمنتظره در پایگاه داده.',
    cause: error,
    stackTrace: stackTrace,
  );
}
