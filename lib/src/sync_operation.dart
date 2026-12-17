import 'retry_policy.dart';
import 'sync_error.dart';
import 'validation.dart';

/// Lifecycle state of a queued operation.
enum SyncOperationStatus {
  /// Waiting to be replayed.
  pending,

  /// Exhausted its retry budget and is kept for inspection.
  failed,
}

/// One user action persisted by the offline sync queue.
final class SyncOperation {
  /// Creates a validated, immutable operation.
  ///
  /// The payload is deep-copied and frozen. Every string, key and JSON
  /// container is checked against the named limits in `sync_limits.dart`.
  factory SyncOperation({
    required String id,
    required String operationType,
    required Map<String, Object?> payload,
    DateTime? createdAt,
    int attempts = 0,
    DateTime? nextAttemptAt,
    String? lastErrorCode,
    SyncOperationStatus status = SyncOperationStatus.pending,
  }) {
    validateOperationId(id);
    validateOperationType(operationType);
    validateAttempts(attempts);
    validateErrorCode(lastErrorCode);
    if (status == SyncOperationStatus.failed && nextAttemptAt != null) {
      throw InvalidOperationError('a failed operation must not have a next attempt time');
    }
    return SyncOperation._(
      id: id,
      operationType: operationType,
      payload: normalizeJsonMap(payload),
      createdAt: (createdAt ?? DateTime.now()).toUtc(),
      attempts: attempts,
      nextAttemptAt: nextAttemptAt?.toUtc(),
      lastErrorCode: lastErrorCode,
      status: status,
    );
  }

  /// Restores an operation from a JSON object produced by [toJson].
  factory SyncOperation.fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) {
      throw InvalidOperationError('serialized operation must be a JSON object');
    }

    String readString(String key) {
      final value = json[key];
      if (value is! String) {
        throw InvalidOperationError('serialized operation field "$key" must be a string');
      }
      return value;
    }

    final id = readString('id');
    final operationType = readString('operationType');
    final payloadValue = json['payload'];
    if (payloadValue is! Map<Object?, Object?>) {
      throw InvalidOperationError('serialized operation payload must be a JSON object');
    }
    final createdAt = _parseUtc(readString('createdAt'), 'createdAt');
    final attemptsValue = json['attempts'];
    if (attemptsValue is! int) {
      throw InvalidOperationError('serialized operation field "attempts" must be an integer');
    }

    final nextValue = json['nextAttemptAt'];
    final DateTime? nextAttemptAt;
    if (nextValue == null) {
      nextAttemptAt = null;
    } else if (nextValue is String) {
      nextAttemptAt = _parseUtc(nextValue, 'nextAttemptAt');
    } else {
      throw InvalidOperationError('serialized operation field "nextAttemptAt" must be a string');
    }

    final lastErrorValue = json['lastErrorCode'];
    final String? lastErrorCode;
    if (lastErrorValue == null) {
      lastErrorCode = null;
    } else if (lastErrorValue is String) {
      lastErrorCode = lastErrorValue;
    } else {
      throw InvalidOperationError('serialized operation field "lastErrorCode" must be a string');
    }

    final status = _statusFromName(readString('status'));
    return SyncOperation(
      id: id,
      operationType: operationType,
      payload: normalizeJsonMap(payloadValue),
      createdAt: createdAt,
      attempts: attemptsValue,
      nextAttemptAt: nextAttemptAt,
      lastErrorCode: lastErrorCode,
      status: status,
    );
  }

  SyncOperation._({
    required this.id,
    required this.operationType,
    required this.payload,
    required this.createdAt,
    required this.attempts,
    required this.nextAttemptAt,
    required this.lastErrorCode,
    required this.status,
  });

  /// Caller-supplied stable identifier.
  final String id;

  /// Operation type understood by the application, for example `notes.create`.
  final String operationType;

  /// Immutable deep copy of the JSON payload.
  final Map<String, Object?> payload;

  /// Creation instant in UTC.
  final DateTime createdAt;

  /// Number of failed attempts already recorded.
  final int attempts;

  /// Earliest instant at which the operation may be replayed.
  final DateTime? nextAttemptAt;

  /// Last safe error code, if the operation has failed at least once.
  final String? lastErrorCode;

  /// Current lifecycle state.
  final SyncOperationStatus status;

  /// Returns whether this operation may be replayed at [now].
  bool isDue(DateTime now) {
    if (status != SyncOperationStatus.pending) {
      return false;
    }
    final next = nextAttemptAt;
    return next == null || !next.isAfter(now.toUtc());
  }

  /// Returns a copy scheduled after a failure with [errorCode].
  SyncOperation scheduledRetry({required DateTime now, required RetryPolicy policy, required String errorCode}) {
    validateErrorCode(errorCode);
    final nextAttempts = attempts + 1;
    if (nextAttempts >= policy.maxAttempts) {
      return _copy(
        payload: payload,
        attempts: nextAttempts,
        nextAttemptAt: null,
        lastErrorCode: errorCode,
        status: SyncOperationStatus.failed,
      );
    }
    return _copy(
      payload: payload,
      attempts: nextAttempts,
      nextAttemptAt: now.toUtc().add(policy.delayForAttempt(nextAttempts)),
      lastErrorCode: errorCode,
      status: SyncOperationStatus.pending,
    );
  }

  /// Returns a copy with [payload] scheduled for another attempt after a
  /// conflict resolution.
  SyncOperation retryWithPayload({
    required Map<String, Object?> payload,
    required DateTime now,
    required RetryPolicy policy,
    required String errorCode,
  }) {
    validateErrorCode(errorCode);
    final normalizedPayload = normalizeJsonMap(payload);
    final nextAttempts = attempts + 1;
    if (nextAttempts >= policy.maxAttempts) {
      return _copy(
        payload: normalizedPayload,
        attempts: nextAttempts,
        nextAttemptAt: null,
        lastErrorCode: errorCode,
        status: SyncOperationStatus.failed,
      );
    }
    return _copy(
      payload: normalizedPayload,
      attempts: nextAttempts,
      nextAttemptAt: now.toUtc().add(policy.delayForAttempt(nextAttempts)),
      lastErrorCode: errorCode,
      status: SyncOperationStatus.pending,
    );
  }

  /// Serializes this operation to a JSON-compatible object.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'operationType': operationType,
    'payload': payload,
    'createdAt': createdAt.toIso8601String(),
    'attempts': attempts,
    'nextAttemptAt': nextAttemptAt?.toIso8601String(),
    'lastErrorCode': lastErrorCode,
    'status': status.name,
  };

  SyncOperation _copy({
    required Map<String, Object?> payload,
    required int attempts,
    required DateTime? nextAttemptAt,
    required String? lastErrorCode,
    required SyncOperationStatus status,
  }) {
    return SyncOperation._(
      id: id,
      operationType: operationType,
      payload: payload,
      createdAt: createdAt,
      attempts: attempts,
      nextAttemptAt: nextAttemptAt,
      lastErrorCode: lastErrorCode,
      status: status,
    );
  }

  @override
  String toString() =>
      'SyncOperation(id: $id, operationType: $operationType, status: ${status.name}, attempts: $attempts)';
}

DateTime _parseUtc(String value, String field) {
  try {
    return DateTime.parse(value).toUtc();
  } on FormatException {
    throw InvalidOperationError('serialized operation $field is invalid');
  }
}

SyncOperationStatus _statusFromName(String value) {
  for (final status in SyncOperationStatus.values) {
    if (status.name == value) {
      return status;
    }
  }
  throw InvalidOperationError('serialized operation status is invalid');
}
