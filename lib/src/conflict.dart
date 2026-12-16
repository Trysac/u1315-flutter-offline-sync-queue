import 'sync_error.dart';
import 'sync_limits.dart';
import 'sync_operation.dart';
import 'validation.dart';

/// Thrown by a sync executor when the server reports a conflict.
class SyncConflictException extends SyncQueueError {
  /// Creates a conflict carrying the server's [serverPayload].
  SyncConflictException({required Map<String, Object?> serverPayload, this.serverVersion})
    : serverPayload = normalizeJsonMap(serverPayload, field: 'serverPayload'),
      super('conflict', 'server rejected the operation with a conflict') {
    final version = serverVersion;
    if (version != null && (version.isEmpty || version.length > maxOperationIdLength)) {
      throw InvalidOperationError('server version must be 1 to $maxOperationIdLength characters');
    }
  }

  /// Immutable server state supplied with the conflict.
  final Map<String, Object?> serverPayload;

  /// Optional server version or ETag.
  final String? serverVersion;
}

/// Outcome chosen by a [ConflictStrategy].
sealed class ConflictResolution {
  /// Creates a conflict resolution.
  const ConflictResolution();
}

/// Retry the operation with a replacement payload.
final class RetryWithPayload extends ConflictResolution {
  /// Creates a retry resolution carrying [payload].
  RetryWithPayload(Map<String, Object?> payload) : payload = normalizeJsonMap(payload);

  /// Payload sent on the next attempt.
  final Map<String, Object?> payload;
}

/// Discard the local operation because the server state wins.
final class DiscardOperation extends ConflictResolution {
  /// Creates a discard resolution.
  const DiscardOperation();
}

/// Chooses how a conflict is resolved.
abstract interface class ConflictStrategy {
  /// Stable strategy name.
  String get name;

  /// Resolves a conflict between [operation] and [serverPayload].
  ConflictResolution resolve({required SyncOperation operation, required Map<String, Object?> serverPayload});
}

/// Keeps the client payload and retries the operation.
final class ClientWinsStrategy implements ConflictStrategy {
  /// Creates a client-wins strategy.
  const ClientWinsStrategy();

  @override
  String get name => 'client-wins';

  @override
  ConflictResolution resolve({required SyncOperation operation, required Map<String, Object?> serverPayload}) =>
      RetryWithPayload(operation.payload);
}

/// Accepts the server state and discards the local operation.
final class ServerWinsStrategy implements ConflictStrategy {
  /// Creates a server-wins strategy.
  const ServerWinsStrategy();

  @override
  String get name => 'server-wins';

  @override
  ConflictResolution resolve({required SyncOperation operation, required Map<String, Object?> serverPayload}) =>
      const DiscardOperation();
}

/// Merges client and server payloads with an application callback.
typedef ConflictMerge = Map<String, Object?> Function(
  Map<String, Object?> clientPayload,
  Map<String, Object?> serverPayload,
);

/// Applies a custom merge function to resolve conflicts.
final class CustomMergeStrategy implements ConflictStrategy {
  /// Creates a custom-merge strategy using [merge].
  const CustomMergeStrategy(this.merge);

  /// Merge callback receiving the frozen client and server payloads.
  final ConflictMerge merge;

  @override
  String get name => 'custom-merge';

  @override
  ConflictResolution resolve({required SyncOperation operation, required Map<String, Object?> serverPayload}) =>
      RetryWithPayload(merge(operation.payload, serverPayload));
}
