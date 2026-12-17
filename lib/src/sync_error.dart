/// Base class for every error thrown by this package.
class SyncQueueError extends ArgumentError {
  /// Creates an error with a stable machine-readable [code] and a safe
  /// [message] that never contains stored payload data.
  SyncQueueError(this.code, String message) : super(message);

  /// Stable machine-readable error code.
  final String code;

  @override
  String toString() => 'SyncQueueError($code): $message';
}

/// Thrown when an operation, identifier or configuration value is invalid.
class InvalidOperationError extends SyncQueueError {
  /// Creates an invalid-operation error with a safe [message].
  InvalidOperationError(String message) : super('invalid-operation', message);
}

/// Thrown when a payload exceeds one of the named size or depth limits.
class PayloadTooLargeError extends SyncQueueError {
  /// Creates a payload-limit error with a safe [message].
  PayloadTooLargeError(String message) : super('payload-too-large', message);
}

/// Thrown when a queue already holds its maximum number of operations.
class QueueFullError extends SyncQueueError {
  /// Creates a queue-full error for a queue with [maxEntries] slots.
  QueueFullError(int maxEntries) : super('queue-full', 'queue is full (maximum $maxEntries operations)');
}

/// Thrown when an operation is attempted while the queue is busy.
class QueueBusyError extends SyncQueueError {
  /// Creates a queue-busy error.
  QueueBusyError() : super('queue-busy', 'queue is busy with another operation');
}

/// Thrown when a storage implementation cannot complete an operation.
class StorageError extends SyncQueueError {
  /// Creates a storage error with a safe [message].
  StorageError(String message) : super('storage-failure', message);
}
