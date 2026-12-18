import 'dart:async';

import 'failure.dart';

/// The outcome of an operation that can fail in an expected way.
///
/// Implemented as a Dart 3 [sealed] class (instead of `dartz`'s `Either`) so
/// that `switch` statements over it are exhaustive at compile time:
///
/// ```dart
/// switch (result) {
///   case Success(:final value): ...
///   case Failed(:final failure): ...
/// }
/// ```
sealed class Result<T> {
  const Result();

  /// Shorthand for `Success<T>(value)`.
  const factory Result.success(T value) = Success<T>;

  /// Shorthand for `Failed<T>(failure)`.
  const factory Result.failure(Failure failure) = Failed<T>;

  bool get isSuccess => this is Success<T>;

  bool get isFailure => this is Failed<T>;

  T? get valueOrNull => switch (this) {
    Success<T>(:final T value) => value,
    Failed<T>() => null,
  };

  Failure? get failureOrNull => switch (this) {
    Success<T>() => null,
    Failed<T>(:final Failure failure) => failure,
  };

  /// Collapses both branches into a single value.
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(Failure failure) onFailure,
  }) => switch (this) {
    Success<T>(:final T value) => onSuccess(value),
    Failed<T>(:final Failure failure) => onFailure(failure),
  };

  /// Transforms the success value, preserving any failure.
  Result<R> map<R>(R Function(T value) transform) => switch (this) {
    Success<T>(:final T value) => Success<R>(transform(value)),
    Failed<T>(:final Failure failure) => Failed<R>(failure),
  };

  /// Chains another fallible operation on the success value.
  Result<R> flatMap<R>(Result<R> Function(T value) transform) => switch (this) {
    Success<T>(:final T value) => transform(value),
    Failed<T>(:final Failure failure) => Failed<R>(failure),
  };

  /// Returns the success value or [fallback] computed from the failure.
  T getOrElse(T Function(Failure failure) fallback) => switch (this) {
    Success<T>(:final T value) => value,
    Failed<T>(:final Failure failure) => fallback(failure),
  };

  /// Runs [action] only when this is a [Failed].
  Result<T> onFailure(void Function(Failure failure) action) {
    if (this case Failed<T>(:final Failure failure)) {
      action(failure);
    }
    return this;
  }
}

/// The operation succeeded with [value].
final class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;

  @override
  bool operator ==(Object other) => other is Success<T> && other.value == value;

  @override
  int get hashCode => Object.hash(Success<T>, value);

  @override
  String toString() => 'Success<$T>($value)';
}

/// The operation failed with [failure].
final class Failed<T> extends Result<T> {
  const Failed(this.failure);

  final Failure failure;

  @override
  bool operator ==(Object other) =>
      other is Failed<T> && other.failure == failure;

  @override
  int get hashCode => Object.hash(Failed<T>, failure);

  @override
  String toString() => 'Failed<$T>($failure)';
}

/// Converts thrown exceptions of [body] into a [Result].
///
/// Use this at the edge of the data layer (SQLite, platform channels, file
/// system). [onError] maps a technical error to a domain [Failure]; the
/// default keeps the error visible instead of silently swallowing it.
Future<Result<T>> runGuarded<T>(
  FutureOr<T> Function() body, {
  Failure Function(Object error, StackTrace stackTrace)? onError,
}) async {
  try {
    return Success<T>(await body());
  } catch (error, stackTrace) {
    return Failed<T>(
      onError?.call(error, stackTrace) ??
          UnexpectedFailure('خطای غیرمنتظره‌ای رخ داد.', error, stackTrace),
    );
  }
}
