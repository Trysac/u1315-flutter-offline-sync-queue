import 'clock.dart';
import 'conflict.dart';
import 'operation_order.dart';
import 'operation_store.dart';
import 'retry_policy.dart';
import 'sync_error.dart';
import 'sync_executor.dart';
import 'sync_limits.dart';
import 'sync_operation.dart';
import 'validation.dart';

/// Outcome counters for one [OfflineSyncQueue.replay] call.
final class SyncRunResult {
  /// Creates a result with the supplied counters.
  const SyncRunResult({
    required this.attempted,
    required this.succeeded,
    required this.retried,
    required this.discarded,
    required this.exhausted,
  });

  /// Number of operations executed during the call.
  final int attempted;

  /// Number of operations executed successfully and removed.
  final int succeeded;

  /// Number of operations scheduled for another attempt.
  final int retried;

  /// Number of operations discarded by a server-wins resolution.
  final int discarded;

  /// Number of operations that exhausted their retry budget.
  final int exhausted;

  /// Number of operations that need another attempt.
  int get failed => retried + exhausted;

  /// Whether no operation was due during the call.
  bool get isEmpty => attempted == 0;

  @override
  String toString() =>
      'SyncRunResult(attempted: $attempted, succeeded: $succeeded, retried: $retried, discarded: $discarded, exhausted: $exhausted)';
}

/// Persistent queue of operations waiting for connectivity.
final class OfflineSyncQueue {
  /// Creates a queue backed by [store] and executed by [executor].
  ///
  /// [clock] supplies every timestamp, making retries deterministic in tests.
  OfflineSyncQueue({
    required this.store,
    required this.executor,
    required this.clock,
    RetryPolicy? retryPolicy,
    this.conflictStrategy = const ClientWinsStrategy(),
    this.maxOperations = maxQueueOperations,
  }) : retryPolicy = retryPolicy ?? RetryPolicy() {
    if (maxOperations < 1 || maxOperations > maxQueueOperations) {
      throw InvalidOperationError('maxOperations must be between 1 and $maxQueueOperations');
    }
  }

  /// Persistent storage for queued operations.
  final OperationStore store;

  /// Remote executor invoked for each due operation.
  final SyncExecutor executor;

  /// Clock used for creation and retry timestamps.
  final Clock clock;

  /// Backoff configuration used after failures and conflicts.
  final RetryPolicy retryPolicy;

  /// Strategy used when the executor reports a conflict.
  final ConflictStrategy conflictStrategy;

  /// Maximum number of operations kept in the queue.
  final int maxOperations;

  final Map<String, SyncOperation> _operations = <String, SyncOperation>{};
  bool _busy = false;

  /// Number of operations currently held by the queue.
  int get length => _operations.length;

  /// Operations in creation order as an immutable list.
  List<SyncOperation> get operations {
    final values = _operations.values.toList();
    values.sort(compareOperations);
    return List<SyncOperation>.unmodifiable(values);
  }

  /// Earliest instant at which a pending operation becomes due.
  ///
  /// Returns null when no pending operation remains. Pending operations without
  /// a scheduled retry make this return the clock's current instant.
  DateTime? get nextWakeUp {
    DateTime? earliest;
    for (final operation in _operations.values) {
      if (operation.status != SyncOperationStatus.pending) {
        continue;
      }
      final next = operation.nextAttemptAt;
      if (next == null) {
        return clock.now().toUtc();
      }
      if (earliest == null) {
        earliest = next;
      } else if (next.isBefore(earliest)) {
        earliest = next;
      }
    }
    return earliest;
  }

  /// Restores every operation from [store], replacing the in-memory view.
  Future<void> load() async {
    _ensureNotBusy();
    _busy = true;
    try {
      final loaded = await store.loadAll();
      if (loaded.length > maxOperations) {
        throw QueueFullError(maxOperations);
      }
      final next = <String, SyncOperation>{};
      for (final operation in loaded) {
        if (next.containsKey(operation.id)) {
          throw InvalidOperationError('store contains duplicate operation ids');
        }
        next[operation.id] = operation;
      }
      _operations
        ..clear()
        ..addAll(next);
    } finally {
      _busy = false;
    }
  }

  /// Creates and persists a new operation.
  Future<SyncOperation> enqueue({
    required String id,
    required String operationType,
    required Map<String, Object?> payload,
  }) async {
    _ensureNotBusy();
    _busy = true;
    try {
      if (_operations.length >= maxOperations) {
        throw QueueFullError(maxOperations);
      }
      if (_operations.containsKey(id)) {
        throw InvalidOperationError('operation id is already queued');
      }
      final operation = SyncOperation(id: id, operationType: operationType, payload: payload, createdAt: clock.now());
      await store.save(operation);
      _operations[id] = operation;
      return operation;
    } finally {
      _busy = false;
    }
  }

  /// Replays up to [maxOperations] due operations in creation order.
  ///
  /// Execution is at-least-once: if the store fails after the executor
  /// succeeded, the operation may be replayed again.
  Future<SyncRunResult> replay({int maxOperations = 50}) async {
    _ensureNotBusy();
    if (maxOperations < 1 || maxOperations > maxReplayBatch) {
      throw InvalidOperationError('maxOperations must be between 1 and $maxReplayBatch');
    }
    _busy = true;
    var attempted = 0;
    var succeeded = 0;
    var retried = 0;
    var discarded = 0;
    var exhausted = 0;
    try {
      final now = clock.now().toUtc();
      final due = _orderedOperations()
          .where((operation) => operation.isDue(now))
          .take(maxOperations)
          .toList(growable: false);
      for (final operation in due) {
        attempted++;
        try {
          await executor.execute(operation);
          await store.delete(operation.id);
          _operations.remove(operation.id);
          succeeded++;
        } on SyncConflictException catch (conflict) {
          final outcome = await _resolveConflict(operation, conflict, now);
          if (outcome == _Outcome.retried) {
            retried++;
          } else if (outcome == _Outcome.discarded) {
            discarded++;
          } else {
            exhausted++;
          }
        } on Object catch (error) {
          final outcome = await _recordFailure(operation, _errorCode(error), now);
          if (outcome == _Outcome.retried) {
            retried++;
          } else if (outcome == _Outcome.discarded) {
            discarded++;
          } else {
            exhausted++;
          }
        }
      }
    } finally {
      _busy = false;
    }
    return SyncRunResult(
      attempted: attempted,
      succeeded: succeeded,
      retried: retried,
      discarded: discarded,
      exhausted: exhausted,
    );
  }

  Future<_Outcome> _resolveConflict(SyncOperation operation, SyncConflictException conflict, DateTime now) async {
    final ConflictResolution resolution;
    try {
      resolution = conflictStrategy.resolve(operation: operation, serverPayload: conflict.serverPayload);
    } on Object catch (_) {
      return _recordFailure(operation, 'conflict-resolution-failed', now);
    }
    switch (resolution) {
      case RetryWithPayload(:final payload):
        final updated = operation.retryWithPayload(
          payload: payload,
          now: now,
          policy: retryPolicy,
          errorCode: 'conflict',
        );
        await store.save(updated);
        _operations[updated.id] = updated;
        return updated.status == SyncOperationStatus.failed ? _Outcome.exhausted : _Outcome.retried;
      case DiscardOperation():
        await store.delete(operation.id);
        _operations.remove(operation.id);
        return _Outcome.discarded;
    }
  }

  Future<_Outcome> _recordFailure(SyncOperation operation, String errorCode, DateTime now) async {
    final updated = operation.scheduledRetry(now: now, policy: retryPolicy, errorCode: errorCode);
    await store.save(updated);
    _operations[updated.id] = updated;
    return updated.status == SyncOperationStatus.failed ? _Outcome.exhausted : _Outcome.retried;
  }

  List<SyncOperation> _orderedOperations() {
    final values = _operations.values.toList();
    values.sort(compareOperations);
    return values;
  }

  String _errorCode(Object error) {
    final code = error is SyncQueueError ? error.code : 'executor-error';
    return isValidErrorCode(code) ? code : 'executor-error';
  }

  void _ensureNotBusy() {
    if (_busy) {
      throw QueueBusyError();
    }
  }
}

enum _Outcome { retried, discarded, exhausted }
