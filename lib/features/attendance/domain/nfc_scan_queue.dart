import 'dart:async';
import 'dart:collection';

import '../../../core/errors/failure.dart';
import '../../../core/errors/result.dart';
import 'attendance_entity.dart';

/// Result of processing a single queued NFC scan.
sealed class ProcessedScanEvent {
  const ProcessedScanEvent({required this.uid, required this.timestamp});

  final String uid;
  final DateTime timestamp;
}

final class ProcessedScanOutcome extends ProcessedScanEvent {
  const ProcessedScanOutcome({
    required super.uid,
    required super.timestamp,
    required this.outcome,
  });

  final CheckInOutcome outcome;
}

final class ProcessedScanError extends ProcessedScanEvent {
  const ProcessedScanError({
    required super.uid,
    required super.timestamp,
    required this.failure,
  });

  final Failure failure;
}

/// What happened to one tap handed to [NfcScanQueue.enqueueScan].
enum ScanEnqueueResult {
  /// Waiting to be processed.
  queued,

  /// Same card again within the hardware debounce window: one physical tap.
  duplicate,

  /// Too many taps waiting; the operator must pause (back-pressure).
  queueFull,

  /// The scanner screen is closing.
  disposed,
}

/// Serialized FIFO queue for rapid consecutive NFC card scans.
///
/// Distinct cards tapped in rapid succession are queued and processed in order
/// without concurrent SQLite write contention or silently dropped scans.
/// Only identical UIDs arriving within [hardwareDebounce] are coalesced.
final class NfcScanQueue {
  NfcScanQueue({
    required Future<Result<CheckInOutcome>> Function(String uid) processor,
    this.hardwareDebounce = const Duration(milliseconds: 1500),
    this.maxPending = 100,
    DateTime Function()? clock,
  }) : _processor = processor,
       _clock = clock ?? DateTime.now;

  final Future<Result<CheckInOutcome>> Function(String uid) _processor;
  final Duration hardwareDebounce;

  /// Back-pressure limit. Taps beyond it are refused, never silently lost.
  final int maxPending;
  final DateTime Function() _clock;

  final Queue<String> _pending = Queue<String>();
  final Map<String, DateTime> _recentAcceptedAt = <String, DateTime>{};
  final StreamController<ProcessedScanEvent> _events =
      StreamController<ProcessedScanEvent>.broadcast();

  bool _isDraining = false;
  bool _disposed = false;

  /// Stream of processed scan outcomes in exact FIFO order.
  Stream<ProcessedScanEvent> get events => _events.stream;

  /// Number of scans currently waiting in the queue.
  int get pendingCount => _pending.length;

  /// How many cards are remembered for the debounce window (memory bound).
  int get rememberedCardCount => _recentAcceptedAt.length;

  /// Whether a scan is being processed right now.
  bool get isBusy => _isDraining;

  /// Enqueues [canonicalUid] unless the exact same UID was just accepted
  /// within [hardwareDebounce]. Returns `true` if queued.
  bool enqueue(String canonicalUid) =>
      enqueueScan(canonicalUid) == ScanEnqueueResult.queued;

  /// Like [enqueue], but says why a tap was not queued.
  ScanEnqueueResult enqueueScan(String canonicalUid) {
    if (_disposed) return ScanEnqueueResult.disposed;

    final DateTime now = _clock();
    final DateTime? lastSeen = _recentAcceptedAt[canonicalUid];
    if (lastSeen != null && now.difference(lastSeen) < hardwareDebounce) {
      return ScanEnqueueResult.duplicate;
    }
    if (_pending.length >= maxPending) {
      // Not remembered as accepted, so the same card can be tapped again
      // as soon as the queue drains.
      return ScanEnqueueResult.queueFull;
    }

    _recentAcceptedAt[canonicalUid] = now;
    _pruneOldTimestamps(now);
    _pending.addLast(canonicalUid);

    if (!_isDraining) {
      unawaited(_drain());
    }
    return ScanEnqueueResult.queued;
  }

  void _pruneOldTimestamps(DateTime now) {
    if (_recentAcceptedAt.length < 64) return;
    _recentAcceptedAt.removeWhere(
      (_, DateTime t) => now.difference(t) >= hardwareDebounce,
    );
  }

  Future<void> _drain() async {
    _isDraining = true;
    try {
      while (_pending.isNotEmpty && !_disposed) {
        final String uid = _pending.removeFirst();
        final DateTime processedAt = _clock();
        try {
          final Result<CheckInOutcome> result = await _processor(uid);
          if (_disposed || _events.isClosed) break;

          result.fold(
            onSuccess: (CheckInOutcome outcome) {
              _events.add(
                ProcessedScanOutcome(
                  uid: uid,
                  timestamp: processedAt,
                  outcome: outcome,
                ),
              );
            },
            onFailure: (Failure failure) {
              _events.add(
                ProcessedScanError(
                  uid: uid,
                  timestamp: processedAt,
                  failure: failure,
                ),
              );
            },
          );
        } catch (error, stackTrace) {
          if (!_disposed && !_events.isClosed) {
            _events.add(
              ProcessedScanError(
                uid: uid,
                timestamp: processedAt,
                failure: UnexpectedFailure(
                  'خطای غیرمنتظره در پردازش کارت.',
                  error,
                  stackTrace,
                ),
              ),
            );
          }
        }
      }
    } finally {
      _isDraining = false;
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _pending.clear();
    _recentAcceptedAt.clear();
    await _events.close();
  }
}
